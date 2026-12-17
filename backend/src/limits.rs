// Uma instância local. A confiança no túnel exige opt-in e escuta local.
use super::*;
use axum::{
    extract::{ConnectInfo, MatchedPath, Request},
    middleware::Next,
};
use std::hash::{BuildHasher, RandomState};
use std::{
    collections::{HashMap, VecDeque},
    net::SocketAddr,
    sync::Mutex,
    time::{Duration, Instant},
};

#[derive(Clone, Copy, Eq, Hash, PartialEq)]
pub enum Action {
    Login,
    Register,
    Refresh,
    Upload,
    Search,
    Friend,
    Export,
    Delete,
}
use Action::*;
impl Action {
    fn policy(self) -> (usize, u64) {
        match self {
            Login => (10, 900),
            Register => (5, 3600),
            Refresh => (30, 900),
            Upload => (10, 60),
            Search => (30, 60),
            Friend => (20, 3600),
            Export => (3, 900),
            Delete => (5, 900),
        }
    }
}

const CAP: usize = 16384;
type Buckets = HashMap<(Action, u64), VecDeque<Instant>>;
#[derive(Default)]
pub struct Limits {
    hash: RandomState,
    state: Mutex<Buckets>,
    lab: bool,
    tunnel: bool,
}
impl Limits {
    pub fn local(tunnel: bool) -> Self {
        let lab = !tunnel
            && cfg!(debug_assertions)
            && env::var("PA_REGRESSION").as_deref() == Ok("paensaio026")
            && env::var("BIND").as_deref() == Ok("127.0.0.1:35489");
        if lab {
            eprintln!("Ensaio local com cotas ampliadas");
        }
        Self {
            lab,
            tunnel,
            ..Self::default()
        }
    }
    pub fn account(&self, action: Action, id: Uuid) -> Result<()> {
        self.hit(action, self.hash.hash_one(("account", id)), Instant::now())
    }
    pub fn handle(&self, action: Action, name: &str) -> Result<()> {
        if name.len() > 24 {
            return Err(BAD);
        }
        self.hit(
            action,
            self.hash
                .hash_one(("handle", name.trim().to_ascii_lowercase())),
            Instant::now(),
        )
    }
    fn hit(&self, action: Action, key: u64, now: Instant) -> Result<()> {
        let (limit, seconds) = action.policy();
        let mut map = self.state.lock().map_err(|_| Error::Slow(1))?;
        if map.len() >= CAP && !map.contains_key(&(action, key)) {
            map.retain(|_, queue| queue.back().is_some_and(|time| *time > now));
            if map.len() >= CAP {
                return Err(Error::Slow(60));
            }
        }
        let q = map.entry((action, key)).or_default();
        while q.front().is_some_and(|t| *t <= now) {
            q.pop_front();
        }
        if q.len() >= limit * if self.lab { 100 } else { 1 } {
            return Err(Error::Slow(
                (q[0].saturating_duration_since(now).as_secs() + 1).min(seconds),
            ));
        }
        q.push_back(now + Duration::from_secs(seconds));
        Ok(())
    }
    pub async fn sweep(self: Arc<Self>) {
        loop {
            tokio::time::sleep(Duration::from_secs(60)).await;
            if let Ok(mut map) = self.state.lock() {
                let now = Instant::now();
                map.retain(|_, queue| queue.back().is_some_and(|time| *time > now));
            }
        }
    }
}

fn client_ip(
    tunnel: bool,
    peer: std::net::IpAddr,
    headers: &axum::http::HeaderMap,
) -> std::net::IpAddr {
    let peer = peer.to_canonical();
    if tunnel && peer.is_loopback() {
        let mut values = headers.get_all("cf-connecting-ip").iter();
        if let (Some(value), None) = (values.next(), values.next()) {
            if let Some(ip) = value
                .to_str()
                .ok()
                .and_then(|s| s.parse::<std::net::IpAddr>().ok())
            {
                return ip.to_canonical();
            }
        }
    }
    peer
}

pub async fn guard(
    State(limits): State<Arc<Limits>>,
    ConnectInfo(peer): ConnectInfo<SocketAddr>,
    route: MatchedPath,
    req: Request,
    next: Next,
) -> Result<Response> {
    let ip = client_ip(limits.tunnel, peer.ip(), req.headers());
    let action = match route.as_str() {
        "/register" | "/auth/register" => Register,
        "/login" => Login,
        "/refresh" => Refresh,
        "/swaps" | "/swaps/{id}/reuse" => Upload,
        "/users/search" => Search,
        "/account/export" => Export,
        "/account/delete" => Delete,
        "/relations/{handle}/{action}" => {
            let (mut parts, body) = req.into_parts();
            let Path((_, op)) = Path::<(String, String)>::from_request_parts(&mut parts, &())
                .await
                .map_err(|_| BAD)?;
            if op == "request" {
                limits.hit(Friend, limits.hash.hash_one(("ip", ip)), Instant::now())?;
            }
            return Ok(next.run(Request::from_parts(parts, body)).await);
        }
        _ => return Ok(next.run(req).await),
    };
    limits.hit(action, limits.hash.hash_one(("ip", ip)), Instant::now())?;
    Ok(next.run(req).await)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn windows() {
        let l = Limits::default();
        let now = Instant::now();
        for action in [
            Login, Register, Refresh, Upload, Search, Friend, Export, Delete,
        ] {
            let (max, secs) = action.policy();
            for _ in 0..max {
                assert!(l.hit(action, 1, now).is_ok())
            }
            assert!(
                matches!(l.hit(action,1,now+Duration::from_millis(100)),Err(Error::Slow(n)) if n==secs)
            );
            assert!(l.hit(action, 2, now).is_ok());
            assert!(l.hit(action, 1, now + Duration::from_secs(secs)).is_ok());
        }
    }
    #[test]
    fn bounded() {
        let l = Limits::default();
        let now = Instant::now();
        for k in 0..CAP {
            assert!(l.hit(Search, k as u64, now).is_ok());
        }
        assert!(l.hit(Search, CAP as u64, now).is_err());
        assert!(l
            .hit(Search, CAP as u64, now + Duration::from_secs(60))
            .is_ok());
    }
    #[test]
    fn races() {
        let l = Limits::default();
        std::thread::scope(|s| {
            let results: Vec<_> = (0..24)
                .map(|_| s.spawn(|| l.handle(Login, "LAB").is_ok()))
                .collect();
            assert_eq!(
                results
                    .into_iter()
                    .map(|r| r.join().unwrap())
                    .filter(|v| *v)
                    .count(),
                10
            );
        });
        assert!(l.handle(Login, "lab").is_err());
    }
}
