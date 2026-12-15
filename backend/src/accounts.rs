use super::*;
use argon2::{
    password_hash::{rand_core::OsRng, SaltString},
    Argon2, PasswordHash, PasswordHasher, PasswordVerifier,
};
use jsonwebtoken::{decode, encode, DecodingKey, EncodingKey, Header, Validation};

#[derive(Serialize, Deserialize)]
struct Claims {
    sub: Uuid,
    sid: Uuid,
    exp: i64,
}
impl FromRequestParts<App> for Me {
    type Rejection = Error;
    async fn from_request_parts(parts: &mut Parts, a: &App) -> Result<Self> {
        let token = parts
            .headers
            .get("authorization")
            .and_then(|h| h.to_str().ok())
            .and_then(|s| s.strip_prefix("Bearer "))
            .ok_or(NO)?;
        let mut validation = Validation::default();
        validation.leeway = 0;
        let data = decode::<Claims>(
            token,
            &DecodingKey::from_secret(a.secret.as_bytes()),
            &validation,
        )
        .map_err(|_| NO)?;
        let valid: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT FROM sessions WHERE id=$1 AND user_id=$2 AND expires_at>now())",
        )
        .bind(data.claims.sid)
        .bind(data.claims.sub)
        .fetch_one(&a.db)
        .await?;
        if !valid {
            return Err(NO);
        }
        Ok(Me(data.claims.sub))
    }
}
#[derive(Deserialize)]
pub(super) struct Credentials {
    handle: String,
    password: String,
}
use sha2::{Digest, Sha256};
const ACCESS_TTL: i64 = 900;
type AuthReply = ([(&'static str, &'static str); 1], Json<Value>);

#[derive(Deserialize)]
pub(super) struct Renewal {
    refresh_token: String,
}

fn new_secret() -> String {
    format!("{}{}", Uuid::new_v4().simple(), Uuid::new_v4().simple())
}
fn digest(token: &str) -> Vec<u8> {
    Sha256::digest(token.as_bytes()).to_vec()
}

fn reply(a: &App, id: Uuid, sid: Uuid, handle: String, refresh_token: String) -> Result<AuthReply> {
    let token = encode(
        &Header::default(),
        &Claims {
            sub: id,
            sid,
            exp: chrono::Utc::now().timestamp() + ACCESS_TTL,
        },
        &EncodingKey::from_secret(a.secret.as_bytes()),
    )
    .map_err(internal)?;
    Ok((
        [("cache-control", "no-store")],
        Json(
            json!({"token":token,"handle":handle,"refresh_token":refresh_token,"expires_in":ACCESS_TTL}),
        ),
    ))
}
async fn session(a: &App, id: Uuid, handle: String) -> Result<AuthReply> {
    let refresh_token = new_secret();
    let sid =
        sqlx::query_scalar("INSERT INTO sessions(user_id,refresh_hash) VALUES($1,$2) RETURNING id")
            .bind(id)
            .bind(digest(&refresh_token))
            .fetch_one(&a.db)
            .await?;
    reply(a, id, sid, handle, refresh_token)
}
pub async fn refresh(State(a): State<App>, Json(c): Json<Renewal>) -> Result<AuthReply> {
    let next = new_secret();
    // PostgreSQL reavalia a condição após aguardar uma atualização concorrente.
    let (sid, id, handle): (Uuid, Uuid, String) = sqlx::query_as(
        "UPDATE sessions AS s SET refresh_hash=$2 FROM users u
 WHERE s.refresh_hash=$1 AND s.user_id=u.id AND s.expires_at>now()
 RETURNING s.id,u.id,u.handle",
    )
    .bind(digest(&c.refresh_token))
    .bind(digest(&next))
    .fetch_optional(&a.db)
    .await?
    .ok_or(NO)?;
    reply(&a, id, sid, handle, next)
}
pub async fn logout(State(a): State<App>, Json(c): Json<Renewal>) -> Result<StatusCode> {
    sqlx::query("DELETE FROM sessions WHERE refresh_hash=$1")
        .bind(digest(&c.refresh_token))
        .execute(&a.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}
pub async fn register(State(a): State<App>, Json(c): Json<Credentials>) -> Result<AuthReply> {
    if !(3..=24).contains(&c.handle.len())
        || !c
            .handle
            .bytes()
            .all(|x| x.is_ascii_lowercase() || x.is_ascii_digit() || x == b'_')
        || c.password.chars().count() < 8
        || c.password.len() > 128
    {
        return Err(BAD);
    }
    let permit = a.slots.clone().acquire_owned().await.map_err(internal)?;
    let hash = tokio::task::spawn_blocking(move || {
        let _guard = permit;
        Argon2::default()
            .hash_password(c.password.as_bytes(), &SaltString::generate(&mut OsRng))
            .map(|x| x.to_string())
            .map_err(internal)
    })
    .await
    .map_err(internal)??;
    let id =
        sqlx::query_scalar("INSERT INTO users(handle,password_hash) VALUES($1,$2) RETURNING id")
            .bind(&c.handle)
            .bind(hash)
            .fetch_one(&a.db)
            .await?;
    session(&a, id, c.handle).await
}
pub async fn login(State(a): State<App>, Json(c): Json<Credentials>) -> Result<AuthReply> {
    if c.password.len() > 128 {
        return Err(NO);
    }
    let (id, hash): (Uuid, String) =
        sqlx::query_as("SELECT id,password_hash FROM users WHERE handle=$1")
            .bind(&c.handle)
            .fetch_optional(&a.db)
            .await?
            .ok_or(NO)?;
    let permit = a.slots.clone().acquire_owned().await.map_err(internal)?;
    tokio::task::spawn_blocking(move || {
        let _guard = permit;
        Argon2::default()
            .verify_password(
                c.password.as_bytes(),
                &PasswordHash::new(&hash).map_err(internal)?,
            )
            .map_err(|_| NO)
    })
    .await
    .map_err(internal)??;
    session(&a, id, c.handle).await
}
#[derive(Deserialize)]
pub struct Page {
    after: Option<i64>,
}

#[derive(Serialize, sqlx::FromRow)]
struct Link {
    seq: i64,
    handle: String,
}

pub async fn friendships(
    State(a): State<App>,
    Me(me): Me,
    Path(kind): Path<String>,
    Query(page): Query<Page>,
) -> Result<([(&'static str, &'static str); 1], Json<serde_json::Value>)> {
    let filter = match kind.as_str() {
        "received" => "NOT accepted AND recipient=$1",
        "sent" => "NOT accepted AND requester=$1",
        "friends" => "accepted AND (requester=$1 OR recipient=$1)",
        _ => return Err(BAD),
    };
    let query = format!(
        "SELECT f.seq,u.handle FROM friendships f
        JOIN users u ON u.id=CASE WHEN requester=$1 THEN recipient ELSE requester END
        WHERE ({filter}) AND f.seq < $2 AND NOT blocked($1,u.id)
        ORDER BY f.seq DESC LIMIT 11"
    );
    let mut items = sqlx::query_as::<_, Link>(&query)
        .bind(me)
        .bind(page.after.unwrap_or(i64::MAX))
        .fetch_all(&a.db)
        .await?;
    let next = if items.len() > 10 {
        items.pop();
        items.last().map(|r| r.seq)
    } else {
        None
    };
    Ok((
        [("cache-control", "no-store")],
        Json(serde_json::json!({"items":items,"next":next})),
    ))
}

#[derive(Deserialize)]
pub struct Version {
    seq: Option<i64>,
}

pub async fn relation(
    State(a): State<App>,
    Me(me): Me,
    Path((h, action)): Path<(String, String)>,
    Query(version): Query<Version>,
) -> Result<StatusCode> {
    let mut tx = a.db.begin().await?;
    let other: Uuid = sqlx::query_scalar("SELECT id FROM users WHERE handle=$1 AND id<>$2")
        .bind(h)
        .bind(me)
        .fetch_one(&mut *tx)
        .await?;
    sqlx::query("SELECT id FROM users WHERE id IN ($1,$2) ORDER BY id FOR UPDATE")
        .bind(me)
        .bind(other)
        .execute(&mut *tx)
        .await?;
    if action != "unblock"
        && action != "block"
        && sqlx::query_scalar::<_, bool>("SELECT blocked($1,$2)")
            .bind(me)
            .bind(other)
            .fetch_one(&mut *tx)
            .await?
    {
        return Err(MISS);
    }
    let del = "DELETE FROM friendships WHERE (requester,recipient) IN (($1,$2),($2,$1))";
    let query = match action.as_str() {
        "accept" | "decline" | "cancel" | "unfriend" => {
            let sql = match action.as_str() {
                "accept" => "UPDATE friendships SET accepted=true WHERE requester=$2 AND recipient=$1 AND NOT accepted AND ($3::bigint IS NULL OR seq=$3)",
                "decline" => "DELETE FROM friendships WHERE requester=$2 AND recipient=$1 AND NOT accepted AND seq=$3",
                "cancel" => "DELETE FROM friendships WHERE requester=$1 AND recipient=$2 AND NOT accepted AND seq=$3",
                _ => "DELETE FROM friendships WHERE accepted AND (requester,recipient) IN (($1,$2),($2,$1)) AND seq=$3",
            };
            // Clientes anteriores já aceitam por @ sem enviar seq.
            sqlx::query(sql).bind(me).bind(other).bind(version.seq)
        }
        _ => {
            let sql = match action.as_str() {
                "request" => "INSERT INTO friendships(requester,recipient) VALUES($1,$2)",
                "follow" => "INSERT INTO follows VALUES($1,$2)",
                "unfollow" => "DELETE FROM follows WHERE follower=$1 AND target=$2",
                "block" => {
                    for s in [
                        del,
                        "DELETE FROM follows WHERE (follower,target) IN (($1,$2),($2,$1))",
                    ] {
                        sqlx::query(s)
                            .bind(me)
                            .bind(other)
                            .execute(&mut *tx)
                            .await?;
                    }
                    "INSERT INTO blocks VALUES($1,$2) ON CONFLICT DO NOTHING"
                }
                "unblock" => "DELETE FROM blocks WHERE blocker=$1 AND target=$2",
                _ => return Err(BAD),
            };
            sqlx::query(sql).bind(me).bind(other)
        }
    };
    let count = query.execute(&mut *tx).await?.rows_affected();
    if count == 0 && action != "block" {
        return Err(MISS);
    }
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Serialize, sqlx::FromRow)]
pub struct Relationship {
    following: bool,
    friendship: String,
    seq: Option<i64>,
}

pub async fn relationship(
    State(a): State<App>,
    Me(me): Me,
    Path(handle): Path<String>,
) -> Result<([(&'static str, &'static str); 1], Json<Relationship>)> {
    let state = sqlx::query_as::<_, Relationship>(
        r#"SELECT EXISTS(SELECT FROM follows WHERE follower=$1 AND target=u.id) AS following,
                  CASE WHEN f.accepted THEN 'friends'
                       WHEN f.requester=$1 THEN 'sent'
                       WHEN f.recipient=$1 THEN 'received'
                       ELSE 'none' END AS friendship,
                  f.seq
           FROM users u
           LEFT JOIN friendships f ON (f.requester,f.recipient) IN (($1,u.id),(u.id,$1))
           WHERE u.handle=$2 AND u.id<>$1 AND NOT blocked($1,u.id)"#,
    )
    .bind(me)
    .bind(handle)
    .fetch_one(&a.db)
    .await?;
    Ok(([("cache-control", "no-store")], Json(state)))
}
