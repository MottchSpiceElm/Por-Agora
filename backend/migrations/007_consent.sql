-- Preserva o texto exato uma vez por versão, sem duplicá-lo por usuário.
CREATE TABLE legal_documents (
    version text PRIMARY KEY CHECK (version ~ '^[0-9a-f]{64}$'),
    body text NOT NULL,
    CHECK (version = encode(sha256(convert_to(body, 'UTF8')), 'hex'))
);
-- Contas preexistentes não recebem declarações retroativas.
CREATE TABLE registration_consents (
    user_id uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    adult_confirmed boolean NOT NULL CHECK (adult_confirmed),
    privacy_accepted boolean NOT NULL CHECK (privacy_accepted),
    terms_accepted boolean NOT NULL CHECK (terms_accepted),
    privacy_version text NOT NULL REFERENCES legal_documents(version),
    terms_version text NOT NULL REFERENCES legal_documents(version),
    accepted_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
