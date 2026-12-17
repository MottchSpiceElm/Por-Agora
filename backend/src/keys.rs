use hkdf::Hkdf;
use sha2::Sha256;

#[derive(Clone)]
pub struct Keys {
    pub jwt: [u8; 32],
    pub renewal: [u8; 32],
}

impl Keys {
    pub fn derive(root: &[u8]) -> Self {
        let kdf = Hkdf::<Sha256>::new(Some(b"por-agora/keys/v1"), root);
        let expand = |label: &[u8]| {
            let mut key = [0; 32];
            kdf.expand(label, &mut key).expect("HKDF-SHA256 32 bytes");
            key
        };
        Self {
            jwt: expand(b"access-jwt/hs256"),
            renewal: expand(b"refresh-successor/hmac-sha256"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn separation_and_stability() {
        let root = uuid::Uuid::new_v4().to_string();
        let a = Keys::derive(root.as_bytes());
        let b = Keys::derive(root.as_bytes());
        let c = Keys::derive(uuid::Uuid::new_v4().as_bytes());
        assert!(a.jwt != a.renewal && a.jwt == b.jwt && a.renewal == b.renewal);
        assert!(a.jwt != c.jwt && a.renewal != c.renewal);
    }
}
