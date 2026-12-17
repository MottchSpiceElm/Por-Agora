use super::*;
use sha2::{Digest, Sha256};
use std::sync::LazyLock;

const PRIVACY: &str = include_str!("legal/privacy.txt");
const TERMS: &str = include_str!("legal/terms.txt");
static PRIVACY_ID: LazyLock<String> = LazyLock::new(|| version(PRIVACY));
static TERMS_ID: LazyLock<String> = LazyLock::new(|| version(TERMS));

fn version(body: &str) -> String {
    format!("{:x}", Sha256::digest(body.as_bytes()))
}

pub async fn notice() -> impl IntoResponse {
    (
        [("cache-control", "no-store")],
        Json(json!({
            "privacy": PRIVACY, "privacy_version": PRIVACY_ID.as_str(),
            "terms": TERMS, "terms_version": TERMS_ID.as_str()
        })),
    )
}

#[derive(Deserialize, Default)]
#[serde(default)]
pub struct Consent {
    adult_confirmed: bool,
    privacy_accepted: bool,
    terms_accepted: bool,
    privacy_version: String,
    terms_version: String,
}

impl Consent {
    pub fn validate(&self) -> std::result::Result<(), &'static str> {
        if !self.adult_confirmed {
            return Err("Confirme que tem 18 anos ou mais.");
        }
        if !self.privacy_accepted || !self.terms_accepted {
            return Err("É necessário aceitar o Aviso de Privacidade e os Termos da Beta.");
        }
        if self.privacy_version != *PRIVACY_ID || self.terms_version != *TERMS_ID {
            return Err("Versão ausente ou desatualizada. Releia os documentos vigentes.");
        }
        Ok(())
    }

    pub async fn record(
        &self,
        tx: &mut sqlx::Transaction<'_, sqlx::Postgres>,
        id: Uuid,
    ) -> Result<()> {
        sqlx::query(
            "INSERT INTO legal_documents(version,body) VALUES ($1,$2),($3,$4)
                     ON CONFLICT(version) DO NOTHING",
        )
        .bind(PRIVACY_ID.as_str())
        .bind(PRIVACY)
        .bind(TERMS_ID.as_str())
        .bind(TERMS)
        .execute(&mut **tx)
        .await?;
        sqlx::query(
            "INSERT INTO registration_consents
            (user_id,adult_confirmed,privacy_accepted,terms_accepted,privacy_version,terms_version)
            VALUES ($1,$2,$3,$4,$5,$6)",
        )
        .bind(id)
        .bind(self.adult_confirmed)
        .bind(self.privacy_accepted)
        .bind(self.terms_accepted)
        .bind(PRIVACY_ID.as_str())
        .bind(TERMS_ID.as_str())
        .execute(&mut **tx)
        .await?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn explicit_current_acceptance() {
        let mut c = Consent::default();
        assert!(c.validate().is_err());
        c.adult_confirmed = true;
        c.privacy_accepted = true;
        c.privacy_version = PRIVACY_ID.clone();
        c.terms_version = TERMS_ID.clone();
        assert!(c.validate().is_err());
        c.terms_accepted = true;
        assert!(c.validate().is_ok());
        c.terms_version = version("outra edição");
        assert!(c.validate().is_err());
    }
    #[test]
    fn texts_are_distinct_drafts() {
        assert_ne!(*PRIVACY_ID, *TERMS_ID);
        for text in [PRIVACY, TERMS] {
            assert!(text.contains("RASCUNHO — Beta Fechada para Revisão Jurídica"));
        }
    }
}
