CREATE TABLE registration_policy (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    mode text NOT NULL DEFAULT 'closed' CHECK (mode IN ('closed', 'invite'))
);
INSERT INTO registration_policy DEFAULT VALUES;

CREATE TABLE invites (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    code_hash bytea NOT NULL UNIQUE CHECK (octet_length(code_hash) = 32),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    expires_at timestamptz NOT NULL,
    revoked_at timestamptz,
    used_at timestamptz,
    CHECK (expires_at > created_at),
    CHECK (revoked_at IS NULL OR used_at IS NULL)
);
