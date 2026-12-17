use axum::{
    extract::{DefaultBodyLimit, FromRequestParts, Multipart, Path, Query, State},
    http::{request::Parts, StatusCode},
    response::{IntoResponse, Response},
    routing::{delete, get, post},
    Json, Router,
};
use object_store::{aws::AmazonS3Builder, local::LocalFileSystem, path::Path as Key, ObjectStore};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sqlx::PgPool;
use std::{env, sync::Arc};
use tokio::sync::Semaphore;
use uuid::Uuid;
mod accounts;
mod erasure;
mod export;
mod keys;
mod legal;
mod limits;
mod photos;
mod search;

#[derive(Clone)]
struct App {
    limits: Arc<limits::Limits>,
    journal: Arc<erasure::Journal>,
    db: PgPool,
    store: Arc<dyn ObjectStore>,
    keys: keys::Keys,
    slots: Arc<Semaphore>,
}
enum Error {
    Http(StatusCode),
    Slow(u64),
}
type Result<T> = std::result::Result<T, Error>;
const BAD: Error = Error::Http(StatusCode::BAD_REQUEST);
const NO: Error = Error::Http(StatusCode::UNAUTHORIZED);
const MISS: Error = Error::Http(StatusCode::NOT_FOUND);
fn internal(_e: impl std::fmt::Display) -> Error {
    eprintln!("Falha interna na API");
    Error::Http(StatusCode::INTERNAL_SERVER_ERROR)
}
impl From<sqlx::Error> for Error {
    fn from(e: sqlx::Error) -> Self {
        match e {
            sqlx::Error::RowNotFound => MISS,
            sqlx::Error::Database(ref d) if d.is_unique_violation() => {
                Error::Http(StatusCode::CONFLICT)
            }
            _ => internal(e),
        }
    }
}
impl IntoResponse for Error {
    fn into_response(self) -> Response {
        match self {
            Self::Http(code) => code.into_response(),
            Self::Slow(seconds) => (
                StatusCode::TOO_MANY_REQUESTS,
                [
                    ("retry-after", seconds.to_string()),
                    ("cache-control", "no-store".into()),
                ],
                Json(json!({"error":"Aguarde antes de tentar novamente."})),
            )
                .into_response(),
        }
    }
}
struct Me(Uuid);
#[derive(Deserialize)]
struct Page {
    scope: Option<String>,
    before: Option<i64>,
    limit: Option<i64>,
}
#[derive(Serialize, sqlx::FromRow)]
struct Card {
    id: Uuid,
    seq: i64,
    handle: String,
    previous: Option<Uuid>,
    caption: String,
    visibility: String,
    created_at: chrono::DateTime<chrono::Utc>,
}
async fn list(a: App, me: Uuid, p: Page, handle: Option<String>) -> Result<Json<Vec<Card>>> {
    let scope = p.scope.as_deref().unwrap_or("discover");
    if !matches!(scope, "discover" | "friends") {
        return Err(BAD);
    }
    let rows = sqlx::query_as::<_, Card>(
        r#"
 SELECT s.id,s.seq,u.handle,prev.id previous,s.caption,s.visibility,s.created_at
 FROM pfp_swaps s JOIN users u ON s.owner=u.id
 LEFT JOIN pfp_swaps prev ON prev.id=s.previous AND prev.owner=s.owner AND visible_to($1,prev.owner,prev.visibility)
 WHERE visible_to($1,s.owner,s.visibility) AND s.seq<$2 AND
 CASE WHEN $3::text IS NOT NULL THEN u.handle=$3
 WHEN $4 THEN friends($1,s.owner) ELSE s.visibility='public' END
 ORDER BY s.seq DESC LIMIT $5"#,
    )
    .bind(me)
    .bind(p.before.unwrap_or(i64::MAX))
    .bind(handle)
    .bind(scope == "friends")
    .bind(p.limit.unwrap_or(10).clamp(1, 10))
    .fetch_all(&a.db)
    .await?;
    Ok(Json(rows))
}
async fn feed(State(a): State<App>, Me(me): Me, Query(p): Query<Page>) -> Result<Json<Vec<Card>>> {
    list(a, me, p, None).await
}
async fn memories(
    State(a): State<App>,
    Me(me): Me,
    Path(h): Path<String>,
    Query(p): Query<Page>,
) -> Result<Json<Vec<Card>>> {
    list(a, me, p, Some(h)).await
}

async fn health(State(a): State<App>) -> StatusCode {
    match sqlx::query("SELECT 1").execute(&a.db).await {
        Ok(_) => StatusCode::OK,
        Err(_) => StatusCode::SERVICE_UNAVAILABLE,
    }
}

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    run().await.map_err(|_| {
        anyhow::anyhow!(
            "Falha de inicialização. Confira configuração, migrações e registro de exclusões."
        )
    })
}

async fn secure(
    State(tunnel): State<bool>,
    req: axum::extract::Request,
    next: axum::middleware::Next,
) -> Response {
    // Clientes móveis normalmente não enviam Origin. Nenhuma origem cruzada.
    let mut origins = req.headers().get_all("origin").iter();
    let origin_ok = match (origins.next(), origins.next()) {
        (None, None) => true,
        (Some(value), None) => tunnel && value == "https://api.poragora.com.br",
        _ => false,
    };
    let mut res = if !origin_ok {
        StatusCode::FORBIDDEN.into_response()
    } else {
        next.run(req).await
    };
    let status = res.status();
    if status.is_client_error()
        && res
            .headers()
            .get("content-type")
            .is_some_and(|v| v.as_bytes().starts_with(b"text/plain"))
    {
        // Rejeições de extratores podem repetir campos recebidos.
        res = status.into_response();
    }
    let h = res.headers_mut();
    if tunnel {
        h.insert(
            "strict-transport-security",
            axum::http::HeaderValue::from_static("max-age=31536000"),
        );
    }
    h.insert(
        "permissions-policy",
        axum::http::HeaderValue::from_static("camera=(), microphone=(), geolocation=()"),
    );
    for (name, value) in [
        ("cache-control", "private, no-store"),
        ("x-content-type-options", "nosniff"),
        ("referrer-policy", "no-referrer"),
        ("cross-origin-resource-policy", "same-origin"),
        (
            "content-security-policy",
            "default-src 'none'; frame-ancestors 'none'",
        ),
    ] {
        h.insert(name, axum::http::HeaderValue::from_static(value));
    }
    res
}

async fn run() -> anyhow::Result<()> {
    let db = PgPool::connect(&env::var("DATABASE_URL")?).await?;
    sqlx::migrate!().run(&db).await?;
    let secret = env::var("JWT_SECRET")?;
    anyhow::ensure!(secret.len() >= 32, "JWT_SECRET curto");
    let store: Arc<dyn ObjectStore> = match env::var("AWS_BUCKET") {
        Ok(bucket) => Arc::new(
            AmazonS3Builder::from_env()
                .with_bucket_name(bucket)
                .build()?,
        ),
        Err(_) => {
            std::fs::create_dir_all("storage")?;
            Arc::new(LocalFileSystem::new_with_prefix("storage")?)
        }
    };
    // A remoção da sessão expirada também descarta seu histórico por cascata.
    let cleanup = db.clone();
    tokio::spawn(async move {
        let mut timer = tokio::time::interval(std::time::Duration::from_secs(3600));
        loop {
            timer.tick().await;
            if sqlx::query("DELETE FROM sessions WHERE expires_at <= now()")
                .execute(&cleanup)
                .await
                .is_err()
            {
                eprintln!("Falha ao limpar sessões expiradas");
            }
        }
    });
    let bind: std::net::SocketAddr = env::var("BIND")
        .unwrap_or("127.0.0.1:3000".into())
        .parse()?;
    let tunnel = env::var("TRUST_CLOUDFLARE_TUNNEL").as_deref() == Ok("true");
    anyhow::ensure!(!tunnel || bind.ip().is_loopback());
    let limits = Arc::new(limits::Limits::local(tunnel));
    tokio::spawn(limits.clone().sweep());
    let state = App {
        limits: limits.clone(),
        db,
        store,
        journal: Arc::new(erasure::Journal::config()?),
        keys: keys::Keys::derive(secret.as_bytes()),
        slots: Arc::new(Semaphore::new(2)),
    };
    if !erasure::boot(&state)
        .await
        .map_err(|_| anyhow::anyhow!("Verifique registro de exclusões, banco e storage"))?
    {
        return Ok(());
    }
    let app = Router::new()
        .route(
            "/account/privacy",
            get(search::privacy).patch(search::update_privacy),
        )
        .route("/account/export", get(export::download))
        .route(
            "/account/delete",
            post(erasure::remove).layer(DefaultBodyLimit::max(2048)),
        )
        .route("/healthz", get(health))
        .route("/legal/notice", get(legal::notice))
        .route("/auth/register", post(accounts::register))
        .route("/register", post(accounts::register))
        .route("/login", post(accounts::login))
        .route("/refresh", post(accounts::refresh))
        .route("/logout", post(accounts::logout))
        .route("/friendships/{kind}", get(accounts::friendships))
        .route("/relations/{handle}", get(accounts::relationship))
        .route("/relations/{handle}/{action}", post(accounts::relation))
        .route("/feed", get(feed))
        .route("/users/search", get(search::users))
        .route("/profiles/{handle}", get(memories))
        .route(
            "/swaps",
            post(photos::upload).layer(DefaultBodyLimit::max(8 * 1024 * 1024 + 16384)),
        )
        .route("/swaps/{id}/reuse", post(photos::reuse))
        .route("/swaps/{id}", delete(photos::remove))
        .route("/media/{id}/{variant}", get(photos::media))
        .layer(DefaultBodyLimit::max(8192))
        .route_layer(axum::middleware::from_fn_with_state(limits, limits::guard))
        .layer(axum::middleware::from_fn_with_state(tunnel, secure))
        .with_state(state);
    let socket = tokio::net::TcpListener::bind(bind).await?;
    anyhow::ensure!(!tunnel || socket.local_addr()?.ip().is_loopback());
    eprintln!("Por Agora: API pronta");
    axum::serve(
        socket,
        app.into_make_service_with_connect_info::<std::net::SocketAddr>(),
    )
    .await?;
    Ok(())
}
