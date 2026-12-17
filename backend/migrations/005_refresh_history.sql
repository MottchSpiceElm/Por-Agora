-- Apenas resumos. As credenciais não são persistidas no servidor.
CREATE TABLE refresh_history (
    token_hash bytea PRIMARY KEY CHECK (octet_length(token_hash) = 32),
    session_id uuid NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
    attempt_hash bytea CHECK (octet_length(attempt_hash) = 32),
    consumed_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX refresh_history_session ON refresh_history(session_id);
