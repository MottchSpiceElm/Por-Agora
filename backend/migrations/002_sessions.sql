CREATE TABLE sessions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    refresh_hash bytea UNIQUE NOT NULL CHECK (octet_length(refresh_hash) = 32),
    expires_at timestamptz NOT NULL DEFAULT (now() + interval '30 days')
);
CREATE INDEX sessions_by_user ON sessions(user_id);
CREATE INDEX sessions_expiry ON sessions(expires_at);
