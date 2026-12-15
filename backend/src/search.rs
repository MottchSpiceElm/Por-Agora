use super::*;

#[derive(Deserialize)]
pub(super) struct Search {
    q: String,
    after: Option<String>,
}

#[derive(Serialize, sqlx::FromRow)]
pub(super) struct Person {
    handle: String,
    photo: Option<Uuid>,
}

#[derive(Serialize)]
pub(super) struct Results {
    items: Vec<Person>,
    next: Option<String>,
}

fn valid(s: &str) -> bool {
    s.len() <= 24
        && s.bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_')
}
pub(super) async fn users(
    State(app): State<App>,
    Me(viewer): Me,
    Query(search): Query<Search>,
) -> Result<([(&'static str, &'static str); 1], Json<Results>)> {
    let raw = search.q.trim();
    let prefix = raw.strip_prefix('@').unwrap_or(raw).to_ascii_lowercase();
    if prefix.len() < 2 || !valid(&prefix) {
        return Err(BAD);
    }
    if let Some(cursor) = &search.after {
        if cursor.len() < 3 || !valid(cursor) || !cursor.starts_with(&prefix) {
            return Err(BAD);
        }
    }
    // '{' vem após 'z' no alfabeto ASCII permitido. '_' é sempre literal.
    let mut items = sqlx::query_as::<_, Person>(
        r#"
        SELECT u.handle, (
            SELECT s.id FROM pfp_swaps s
            WHERE s.owner=u.id AND visible_to($1,s.owner,s.visibility)
            ORDER BY s.seq DESC LIMIT 1
        ) AS photo
        FROM users u
        WHERE u.id<>$1 AND NOT blocked($1,u.id)
          AND u.handle COLLATE "C" >= $2 AND u.handle COLLATE "C" < $3
          AND u.handle COLLATE "C" > $4
        ORDER BY u.handle COLLATE "C" LIMIT 11
    "#,
    )
    .bind(viewer)
    .bind(&prefix)
    .bind(format!("{prefix}{{"))
    .bind(search.after.unwrap_or_default())
    .fetch_all(&app.db)
    .await?;
    let next = if items.len() > 10 {
        items.pop();
        items.last().map(|p| p.handle.clone())
    } else {
        None
    };
    Ok((
        [("cache-control", "private, no-store")],
        Json(Results { items, next }),
    ))
}
