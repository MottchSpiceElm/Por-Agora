use super::*;
use sha2::{Digest, Sha256};
use std::io::{Seek, Write};
use zip::{write::SimpleFileOptions, ZipWriter};

fn put(
    z: &mut ZipWriter<std::fs::File>,
    hashes: &mut Value,
    name: &str,
    data: &[u8],
) -> Result<()> {
    z.start_file(
        name,
        SimpleFileOptions::default().compression_method(zip::CompressionMethod::Stored),
    )
    .map_err(internal)?;
    z.write_all(data).map_err(internal)?;
    hashes[name] = json!(format!("{:x}", Sha256::digest(data)));
    Ok(())
}
pub async fn download(State(a): State<App>, Me(id): Me) -> Result<Response> {
    a.limits.account(limits::Action::Export, id)?;
    let _guard = a.slots.acquire().await.map_err(internal)?;
    let mut tx = a.db.begin().await?;
    sqlx::query("SET LOCAL TIME ZONE 'UTC'")
        .execute(&mut *tx)
        .await?;
    sqlx::query("SELECT id FROM users WHERE id=$1 AND is_active FOR UPDATE")
        .bind(id)
        .fetch_one(&mut *tx)
        .await?;
    let mut z = ZipWriter::new(tempfile::tempfile().map_err(internal)?);
    let mut hashes = json!({});
    let sections = [
        (
            "account.json",
            r#"SELECT jsonb_build_object(
            'id',id,'handle',handle,'created_at',created_at,'searchable',searchable,
            'registration_consents',(SELECT to_jsonb(c) FROM registration_consents c WHERE user_id=$1))
            FROM users WHERE id=$1"#,
        ),
        (
            "pfp_swaps.json",
            r#"SELECT COALESCE(jsonb_agg(
            (to_jsonb(s)-'previous') || jsonb_build_object('previous',p.id) ORDER BY s.seq),'[]')
            FROM pfp_swaps s LEFT JOIN pfp_swaps p ON p.id=s.previous AND p.owner=s.owner
            WHERE s.owner=$1"#,
        ),
        (
            "relations.json",
            r#"SELECT jsonb_build_object(
            'friendships',ARRAY(SELECT jsonb_build_object(
              'requester',requester,'recipient',recipient,'accepted',accepted)
              FROM friendships JOIN users u ON u.id=CASE WHEN requester=$1 THEN recipient ELSE requester END
              WHERE (requester=$1 OR recipient=$1) AND u.is_active AND NOT blocked($1,u.id)),
            'blocks',ARRAY(SELECT target FROM blocks WHERE blocker=$1),
            'following',ARRAY(SELECT target FROM follows JOIN users u ON u.id=target
              WHERE follower=$1 AND u.is_active AND NOT blocked($1,target)),
            'followers',ARRAY(SELECT follower FROM follows JOIN users u ON u.id=follower
              WHERE target=$1 AND u.is_active AND NOT blocked($1,follower)))"#,
        ),
    ];
    for (name, q) in sections {
        let value = sqlx::query_scalar::<_, Value>(q)
            .bind(id)
            .fetch_one(&mut *tx)
            .await?;
        put(
            &mut z,
            &mut hashes,
            name,
            &serde_json::to_vec(&value).map_err(internal)?,
        )?;
    }
    for asset in
        sqlx::query_scalar::<_, Uuid>("SELECT DISTINCT asset FROM pfp_swaps WHERE owner=$1")
            .bind(id)
            .fetch_all(&mut *tx)
            .await?
    {
        for name in ["feed", "thumb"] {
            let data = a
                .store
                .get(&photos::key(id, asset, name))
                .await
                .map_err(internal)?
                .bytes()
                .await
                .map_err(internal)?;
            put(
                &mut z,
                &mut hashes,
                &format!("images/{asset}/{name}.webp"),
                &data,
            )?;
        }
    }
    tx.commit().await?;
    let manifest = json!({"format_version":1,"generated_at":chrono::Utc::now(),"sha256":hashes});
    put(
        &mut z,
        &mut hashes,
        "manifest.json",
        &serde_json::to_vec(&manifest).map_err(internal)?,
    )?;
    let mut f = z.finish().map_err(internal)?;
    f.rewind().map_err(internal)?;
    Response::builder()
        .header("Content-Type", "application/zip")
        .header("Cache-Control", "private, no-store")
        .header("Content-Disposition", "attachment; filename=por-agora.zip")
        .header("Content-Length", f.metadata().map_err(internal)?.len())
        .body(axum::body::Body::from_stream(
            tokio_util::io::ReaderStream::new(tokio::fs::File::from_std(f)),
        ))
        .map_err(internal)
}
