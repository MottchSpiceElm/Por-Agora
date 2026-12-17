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
        let data = decode::<Claims>(token, &DecodingKey::from_secret(&a.keys.jwt), &validation)
            .map_err(|_| NO)?;
        let valid: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.id=$1 AND s.user_id=$2 AND s.expires_at>now() AND u.is_active)",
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
    invite: Option<String>,
}
use sha2::{Digest, Sha256};
const ACCESS_TTL: i64 = 900;
type AuthReply = ([(&'static str, &'static str); 1], Json<Value>);

#[derive(Deserialize)]
pub(super) struct Renewal {
    refresh_token: String,
    attempt_id: Option<String>,
}

fn new_secret() -> String {
    format!("{}{}", Uuid::new_v4().simple(), Uuid::new_v4().simple())
}
fn digest(token: &str) -> Vec<u8> {
    Sha256::digest(token.as_bytes()).to_vec()
}

fn reply(
    a: &App,
    id: Uuid,
    sid: Uuid,
    handle: String,
    refresh_token: String,
    issued: i64,
) -> Result<AuthReply> {
    let token = encode(
        &Header::default(),
        &Claims {
            sub: id,
            sid,
            exp: issued + ACCESS_TTL,
        },
        &EncodingKey::from_secret(&a.keys.jwt),
    )
    .map_err(internal)?;
    Ok((
        [("cache-control", "no-store")],
        Json(
            json!({"token":token,"handle":handle,"refresh_token":refresh_token,"expires_in":ACCESS_TTL}),
        ),
    ))
}
async fn session(
    a: &App,
    db: &mut sqlx::PgConnection,
    id: Uuid,
    handle: String,
) -> Result<AuthReply> {
    let refresh_token = new_secret();
    let sid =
        sqlx::query_scalar("INSERT INTO sessions(user_id,refresh_hash) VALUES($1,$2) RETURNING id")
            .bind(id)
            .bind(digest(&refresh_token))
            .fetch_one(db)
            .await?;
    reply(
        a,
        id,
        sid,
        handle,
        refresh_token,
        chrono::Utc::now().timestamp(),
    )
}
// O segredo de entrada tem alta entropia. O mesmo pedido reproduz a saída
// sem armazenar uma cópia recuperável do próximo token no PostgreSQL.
fn successor(a: &App, sid: Uuid, old: &str, attempt: &str) -> String {
    use hmac::{Hmac, Mac};
    let mut mac = Hmac::<Sha256>::new_from_slice(&a.keys.renewal).expect("HMAC key");
    mac.update(b"por-agora/refresh/v1\0");
    mac.update(sid.as_bytes());
    mac.update(old.as_bytes());
    mac.update(attempt.as_bytes());
    format!("{:x}", mac.finalize().into_bytes())
}

async fn lock_session(
    tx: &mut sqlx::Transaction<'_, sqlx::Postgres>,
    hash: &[u8],
) -> Result<Option<(Uuid, Uuid, String, bool)>> {
    // Primeiro resolve o id estável. O segundo SELECT espera o lock do id
    // mesmo quando uma rotação concorrente acaba de mudar refresh_hash.
    let sid: Option<Uuid> = sqlx::query_scalar(
        "SELECT id FROM sessions WHERE refresh_hash=$1
         UNION ALL SELECT session_id FROM refresh_history WHERE token_hash=$1 LIMIT 1",
    )
    .bind(hash)
    .fetch_optional(&mut **tx)
    .await?;
    let Some(sid) = sid else { return Ok(None) };
    Ok(sqlx::query_as(
        "SELECT s.id,s.user_id,u.handle,s.refresh_hash=$2
         FROM sessions s JOIN users u ON u.id=s.user_id
         WHERE s.id=$1 AND u.is_active AND s.expires_at>clock_timestamp() FOR UPDATE OF s",
    )
    .bind(sid)
    .bind(hash)
    .fetch_optional(&mut **tx)
    .await?)
}

pub async fn refresh(State(a): State<App>, Json(c): Json<Renewal>) -> Result<AuthReply> {
    let old = digest(&c.refresh_token);
    let mut tx = a.db.begin().await?;
    let (sid, id, handle, current) = lock_session(&mut tx, &old).await?.ok_or(NO)?;
    a.limits.account(limits::Action::Refresh, id)?;
    let attempt = c.attempt_id.as_deref();
    let valid =
        attempt.filter(|s| s.len() == 64 && s.bytes().all(|b| matches!(b,b'0'..=b'9'|b'a'..=b'f')));
    let next = match valid {
        Some(key) => successor(&a, sid, &c.refresh_token, key),
        None => new_secret(),
    };
    let issued: i64 = if current {
        if attempt.is_some() && valid.is_none() {
            return Err(BAD);
        }
        let issued = sqlx::query_scalar(
            "INSERT INTO refresh_history(token_hash,session_id,attempt_hash)
             VALUES($1,$2,$3) RETURNING floor(extract(epoch FROM consumed_at))::bigint",
        )
        .bind(&old)
        .bind(sid)
        .bind(valid.map(digest))
        .fetch_one(&mut *tx)
        .await?;
        sqlx::query("UPDATE sessions SET refresh_hash=$1 WHERE id=$2")
            .bind(digest(&next))
            .bind(sid)
            .execute(&mut *tx)
            .await?;
        issued
    } else {
        // Mesmo pedido, no prazo e sem outra rotação posterior.
        let retry: Option<i64> = sqlx::query_scalar(
            "SELECT floor(extract(epoch FROM h.consumed_at))::bigint
             FROM refresh_history h JOIN sessions s ON s.id=h.session_id
             WHERE h.token_hash=$1 AND h.session_id=$2 AND h.attempt_hash=$3
             AND h.consumed_at + interval '10 seconds' > clock_timestamp()
             AND s.refresh_hash=$4",
        )
        .bind(&old)
        .bind(sid)
        .bind(valid.map(digest))
        .bind(digest(&next))
        .fetch_optional(&mut *tx)
        .await?;
        let Some(issued) = retry else {
            sqlx::query("DELETE FROM sessions WHERE id=$1")
                .bind(sid)
                .execute(&mut *tx)
                .await?;
            tx.commit().await?;
            return Err(NO);
        };
        issued
    };
    let response = reply(&a, id, sid, handle, next, issued)?;
    tx.commit().await?;
    Ok(response)
}

pub async fn logout(State(a): State<App>, Json(c): Json<Renewal>) -> Result<StatusCode> {
    let mut tx = a.db.begin().await?;
    if let Some((sid, _, _, _)) = lock_session(&mut tx, &digest(&c.refresh_token)).await? {
        sqlx::query("DELETE FROM sessions WHERE id=$1")
            .bind(sid)
            .execute(&mut *tx)
            .await?;
    }
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
const CLOSED: Error = Error::Http(StatusCode::FORBIDDEN);
const INVALID_INVITE: Error = Error::Http(StatusCode::GONE);

#[derive(Deserialize)]
pub struct Registration {
    #[serde(flatten)]
    credentials: Credentials,
    #[serde(flatten)]
    consent: legal::Consent,
}

pub async fn register(
    State(a): State<App>,
    body: std::result::Result<Json<Registration>, axum::extract::rejection::JsonRejection>,
) -> Response {
    let Ok(Json(input)) = body else {
        return (
            StatusCode::UNPROCESSABLE_ENTITY,
            Json(json!({"error":"Dados de cadastro ou confirmações inválidos."})),
        )
            .into_response();
    };
    if let Err(message) = input.consent.validate() {
        return (
            StatusCode::UNPROCESSABLE_ENTITY,
            Json(json!({"error":message})),
        )
            .into_response();
    }
    create_account(a, input.credentials, input.consent)
        .await
        .into_response()
}

async fn create_account(a: App, c: Credentials, consent: legal::Consent) -> Result<AuthReply> {
    a.limits.handle(limits::Action::Register, &c.handle)?;
    // Filtre o pedido antes do trabalho caro. Revalide sob lock na transação.
    let enabled = sqlx::query_scalar::<_, bool>(
        "SELECT EXISTS(SELECT FROM registration_policy WHERE singleton AND mode='invite')",
    )
    .fetch_one(&a.db)
    .await?;
    if !enabled {
        return Err(CLOSED);
    }
    let code = c
        .invite
        .as_deref()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    if code.len() != 32 || !code.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(INVALID_INVITE);
    }
    let code_hash = digest(&code);
    let usable = sqlx::query_scalar::<_, bool>(
        "SELECT EXISTS(SELECT FROM invites WHERE code_hash=$1 AND used_at IS NULL
         AND revoked_at IS NULL AND expires_at>clock_timestamp())",
    )
    .bind(&code_hash)
    .fetch_one(&a.db)
    .await?;
    if !usable {
        return Err(INVALID_INVITE);
    }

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
    let mut tx = a.db.begin().await?;
    sqlx::query("SELECT FROM registration_policy WHERE singleton AND mode='invite' FOR SHARE")
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(CLOSED)?;
    // O UPDATE serializa o consumo e a revogação de um mesmo código.
    let claimed = sqlx::query(
        "UPDATE invites SET used_at=clock_timestamp()
        WHERE code_hash=$1 AND used_at IS NULL AND revoked_at IS NULL
        AND expires_at>clock_timestamp()",
    )
    .bind(&code_hash)
    .execute(&mut *tx)
    .await?;
    if claimed.rows_affected() != 1 {
        return Err(INVALID_INVITE);
    }
    // Só o cadastro por convite participa desta regra da beta.
    // Preserve o padrão restritivo do banco para outras origens.
    let id = sqlx::query_scalar(
        "INSERT INTO users(handle,password_hash,searchable) VALUES($1,$2,true) RETURNING id",
    )
    .bind(&c.handle)
    .bind(hash)
    .fetch_one(&mut *tx)
    .await?;
    consent.record(&mut tx, id).await?;
    let grant = session(&a, &mut tx, id, c.handle).await?;
    tx.commit().await?;
    Ok(grant)
}
pub async fn login(State(a): State<App>, Json(c): Json<Credentials>) -> Result<AuthReply> {
    a.limits.handle(limits::Action::Login, &c.handle)?;
    if c.password.len() > 128 {
        return Err(NO);
    }
    let (id, hash): (Uuid, String) =
        sqlx::query_as("SELECT id,password_hash FROM users WHERE handle=$1 AND is_active")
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
    let mut tx = a.db.begin().await?;
    sqlx::query("SELECT id FROM users WHERE id=$1 AND is_active FOR SHARE")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(NO)?;
    let grant = session(&a, &mut tx, id, c.handle).await?;
    tx.commit().await?;
    Ok(grant)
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
        WHERE u.is_active AND ({filter}) AND f.seq < $2 AND NOT blocked($1,u.id)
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
    if action == "request" {
        a.limits.account(limits::Action::Friend, me)?;
    }
    let other: Uuid = sqlx::query_scalar("SELECT id FROM users WHERE handle=$1 AND id<>$2")
        .bind(h)
        .bind(me)
        .fetch_one(&mut *tx)
        .await?;
    let locked = sqlx::query_scalar::<_, Uuid>(
        "SELECT id FROM users WHERE is_active AND id IN ($1,$2) ORDER BY id FOR UPDATE",
    )
    .bind(me)
    .bind(other)
    .fetch_all(&mut *tx)
    .await?;
    if locked.len() != 2 {
        return Err(MISS);
    }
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
                "accept" => "UPDATE friendships SET accepted=true WHERE requester=$2 AND recipient=$1 AND NOT accepted AND seq=$3",
                "decline" => "DELETE FROM friendships WHERE requester=$2 AND recipient=$1 AND NOT accepted AND seq=$3",
                "cancel" => "DELETE FROM friendships WHERE requester=$1 AND recipient=$2 AND NOT accepted AND seq=$3",
                _ => "DELETE FROM friendships WHERE accepted AND (requester,recipient) IN (($1,$2),($2,$1)) AND seq=$3",
            };
            if version.seq.is_none() {
                return Err(BAD);
            }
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
           WHERE u.is_active AND u.handle=$2 AND u.id<>$1 AND NOT blocked($1,u.id)"#,
    )
    .bind(me)
    .bind(handle)
    .fetch_one(&a.db)
    .await?;
    Ok(([("cache-control", "no-store")], Json(state)))
}
