-- Não inventar a data de criação de contas antigas.
ALTER TABLE users ADD COLUMN created_at timestamptz;
ALTER TABLE users ALTER COLUMN created_at SET DEFAULT clock_timestamp();
CREATE TABLE erasure_ledger (
    tag text PRIMARY KEY CHECK (tag ~ '^[0-9a-f]{64}$')
);
-- Sem FK de propósito. A fila sobrevive à remoção do titular.
CREATE TABLE erasure_pending (owner uuid PRIMARY KEY);
