use super::*;
use argon2::{Argon2, PasswordHash, PasswordVerifier};
use futures_util::TryStreamExt;
use hmac::{Hmac, Mac};
use sha2::Sha256;
use std::{collections::BTreeSet, io::Write, path::PathBuf};
type Tx<'a> = sqlx::Transaction<'a, sqlx::Postgres>;
type Tags = BTreeSet<String>;

pub struct Journal {
    path: PathBuf,
    key: String,
}
impl Journal {
    pub fn config() -> anyhow::Result<Self> {
        let key = env::var("ERASURE_KEY")?;
        anyhow::ensure!(
            key.len() == 64
                && key.bytes().all(|c| c.is_ascii_hexdigit())
                && key != env::var("JWT_SECRET")?
        );
        Ok(Self {
            path: env::var("ERASURE_FILE")?.into(),
            key,
        })
    }
    fn sign(&self, domain: &[u8], data: &[u8]) -> String {
        let mut h = Hmac::<Sha256>::new_from_slice(self.key.as_bytes()).unwrap();
        h.update(domain);
        h.update(data);
        format!("{:x}", h.finalize().into_bytes())
    }
    fn tag(&self, id: Uuid) -> String {
        self.sign(b"account-v1:", id.as_bytes())
    }
    fn write(&self, tags: &Tags) -> anyhow::Result<()> {
        let dir = self.path.parent().unwrap();
        let mut f = tempfile::NamedTempFile::new_in(dir)?;
        let data = serde_json::to_vec(tags)?;
        writeln!(f, "{}", self.sign(b"ledger-v1:", &data))?;
        f.write_all(&data)?;
        f.as_file().sync_all()?;
        f.persist(&self.path)?;
        std::fs::File::open(dir)?.sync_all()?;
        Ok(())
    }
    fn read(&self) -> anyhow::Result<Tags> {
        let raw = std::fs::read_to_string(&self.path)?;
        let (mac, data) = raw
            .split_once('\n')
            .ok_or_else(|| anyhow::anyhow!("Registro incompleto"))?;
        anyhow::ensure!(
            self.sign(b"ledger-v1:", data.as_bytes()) == mac,
            "Registro inválido"
        );
        Ok(serde_json::from_str(data)?)
    }
    async fn checked(&self, tx: &mut Tx<'_>) -> anyhow::Result<Tags> {
        sqlx::query("SELECT pg_advisory_xact_lock(802504)")
            .execute(&mut **tx)
            .await?;
        let tags = self.read()?;
        for tag in sqlx::query_scalar::<_, String>("SELECT tag FROM erasure_ledger")
            .fetch_all(&mut **tx)
            .await?
        {
            anyhow::ensure!(tags.contains(&tag), "Registro desatualizado");
        }
        Ok(tags)
    }
}
async fn erase(tx: &mut Tx<'_>, id: Uuid) -> sqlx::Result<()> {
    sqlx::query("INSERT INTO erasure_pending VALUES ($1) ON CONFLICT DO NOTHING")
        .bind(id)
        .execute(&mut **tx)
        .await?;
    sqlx::query("DELETE FROM users WHERE id=$1")
        .bind(id)
        .execute(&mut **tx)
        .await?;
    Ok(())
}
async fn clean(a: &App, id: Uuid) -> anyhow::Result<()> {
    let mut stream = a.store.list(Some(&Key::from(format!("pfps/{id}"))));
    while let Some(meta) = stream.try_next().await? {
        a.store.delete(&meta.location).await?;
    }
    sqlx::query("DELETE FROM erasure_pending WHERE owner=$1")
        .bind(id)
        .execute(&a.db)
        .await?;
    Ok(())
}
async fn drain(a: &App) -> anyhow::Result<()> {
    let mut failed = false;
    for id in sqlx::query_scalar("SELECT owner FROM erasure_pending")
        .fetch_all(&a.db)
        .await?
    {
        failed |= clean(a, id).await.is_err();
    }
    anyhow::ensure!(!failed, "Limpeza pendente");
    Ok(())
}
pub async fn boot(a: &App) -> anyhow::Result<bool> {
    use sha2::Digest;
    let args: Vec<_> = env::args().skip(1).collect();
    let j = &a.journal;
    let mut tx = a.db.begin().await?;
    match args.as_slice() {
        [] => {}
        [s] if s == "--init-ledger" => {
            sqlx::query("SELECT pg_advisory_xact_lock(802504)")
                .execute(&mut *tx)
                .await?;
            anyhow::ensure!(!j.path.try_exists()? && !sqlx::query_scalar::<_,bool>("SELECT EXISTS(SELECT FROM erasure_ledger) OR EXISTS(SELECT FROM users) OR EXISTS(SELECT FROM erasure_pending)").fetch_one(&mut *tx).await?,"Inicialização exige banco vazio e arquivo novo");
            j.write(&Tags::new())?;
            return Ok(false);
        }
        [s] if s == "--restore-ledger" => {
            let expected = env::var("LATEST_LEDGER_SHA256")?;
            anyhow::ensure!(
                expected == format!("{:x}", Sha256::digest(std::fs::read(&j.path)?)),
                "Confira a cópia externa atual"
            );
            sqlx::query("DELETE FROM sessions")
                .execute(&mut *tx)
                .await?;
            sqlx::query("UPDATE registration_policy SET mode='closed'")
                .execute(&mut *tx)
                .await?;
            sqlx::query(
                "UPDATE invites SET revoked_at=now() WHERE used_at IS NULL AND revoked_at IS NULL",
            )
            .execute(&mut *tx)
            .await?;
        }
        _ => anyhow::bail!("Opção inválida"),
    }
    let tags = j.checked(&mut tx).await?;
    for tag in &tags {
        sqlx::query("INSERT INTO erasure_ledger VALUES($1) ON CONFLICT DO NOTHING")
            .bind(tag)
            .execute(&mut *tx)
            .await?;
    }
    let mut ids = sqlx::query_scalar::<_, Uuid>("SELECT id FROM users")
        .fetch_all(&mut *tx)
        .await?;
    // Inclui objetos de uma cópia de storage com horário diferente do banco.
    let mut objects = a.store.list(Some(&Key::from("pfps")));
    while let Some(meta) = objects.try_next().await? {
        if let Some(id) = meta
            .location
            .as_ref()
            .split('/')
            .nth(1)
            .and_then(|s| Uuid::parse_str(s).ok())
        {
            ids.push(id)
        }
    }
    ids.sort();
    ids.dedup();
    for id in ids {
        if tags.contains(&j.tag(id)) {
            erase(&mut tx, id).await?;
        }
    }
    tx.commit().await?;
    drain(a).await?;
    if !args.is_empty() {
        return Ok(false);
    }
    let app = a.clone();
    tokio::spawn(async move {
        loop {
            tokio::time::sleep(std::time::Duration::from_secs(60)).await;
            if drain(&app).await.is_err() {
                eprintln!("Limpeza pendente");
            }
        }
    });
    Ok(true)
}
#[derive(Deserialize)]
pub struct Confirm {
    password: String,
}
pub async fn remove(
    State(a): State<App>,
    Me(id): Me,
    Json(c): Json<Confirm>,
) -> Result<StatusCode> {
    a.limits.account(limits::Action::Delete, id)?;
    if c.password.len() > 128 {
        return Err(BAD);
    }
    let permit = a.slots.clone().acquire_owned().await.map_err(internal)?;
    let hash: String = sqlx::query_scalar("SELECT password_hash FROM users WHERE id=$1")
        .bind(id)
        .fetch_one(&a.db)
        .await?;
    let check = hash.clone();
    if !tokio::task::spawn_blocking(move || {
        let _guard = permit;
        PasswordHash::new(&check).is_ok_and(|p| {
            Argon2::default()
                .verify_password(c.password.as_bytes(), &p)
                .is_ok()
        })
    })
    .await
    .map_err(internal)?
    {
        return Err(Error::Http(StatusCode::FORBIDDEN));
    }
    // Termina mesmo se o aparelho perder a conexão durante a operação.
    tokio::spawn(async move {
        let mut tx = a.db.begin().await?;
        let mut tags = a.journal.checked(&mut tx).await.map_err(internal)?;
        sqlx::query("SELECT id FROM users WHERE id=$1 AND password_hash=$2 FOR UPDATE")
            .bind(id)
            .bind(hash)
            .fetch_one(&mut *tx)
            .await?;
        let tag = a.journal.tag(id);
        sqlx::query("INSERT INTO erasure_ledger VALUES($1)")
            .bind(&tag)
            .execute(&mut *tx)
            .await?;
        erase(&mut tx, id).await?;
        tags.insert(tag);
        a.journal.write(&tags).map_err(internal)?;
        tx.commit().await?;
        Ok(if clean(&a, id).await.is_ok() {
            StatusCode::NO_CONTENT
        } else {
            StatusCode::ACCEPTED
        })
    })
    .await
    .map_err(internal)?
}
#[test]
fn authenticated_file() {
    let d = tempfile::tempdir().unwrap();
    let j = Journal {
        key: Uuid::new_v4().to_string(),
        path: d.path().join("journal"),
    };
    let tags = Tags::from([j.tag(Uuid::new_v4())]);
    j.write(&tags).unwrap();
    assert_eq!(j.read().unwrap(), tags);
    std::fs::write(&j.path, b"invalid\n[]").unwrap();
    assert!(j.read().is_err());
}
