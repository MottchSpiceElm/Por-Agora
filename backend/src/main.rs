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
mod photos;
mod search;

#[derive(Clone)]
struct App {
    db: PgPool,
    store: Arc<dyn ObjectStore>,
    secret: String,
    slots: Arc<Semaphore>,
}
struct Error(StatusCode);
type Result<T> = std::result::Result<T, Error>;
const BAD: Error = Error(StatusCode::BAD_REQUEST);
const NO: Error = Error(StatusCode::UNAUTHORIZED);
const MISS: Error = Error(StatusCode::NOT_FOUND);
fn internal(e: impl std::fmt::Display) -> Error {
    eprintln!("{e}");
    Error(StatusCode::INTERNAL_SERVER_ERROR)
}
impl From<sqlx::Error> for Error {
    fn from(e: sqlx::Error) -> Self {
        match e {
            sqlx::Error::RowNotFound => MISS,
            sqlx::Error::Database(ref d) if d.is_unique_violation() => Error(StatusCode::CONFLICT),
            _ => internal(e),
        }
    }
}
impl IntoResponse for Error {
    fn into_response(self) -> Response {
        self.0.into_response()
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
 LEFT JOIN pfp_swaps prev ON prev.id=s.previous AND visible_to($1,prev.owner,prev.visibility)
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
    let app = Router::new()
        .route("/healthz", get(health))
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
        .with_state(App {
            db,
            store,
            secret,
            slots: Arc::new(Semaphore::new(2)),
        });
    let socket =
        tokio::net::TcpListener::bind(env::var("BIND").unwrap_or("127.0.0.1:3000".into())).await?;
    axum::serve(socket, app).await?;
    Ok(())
}
