-- Sem adesão retroativa, inclusive para contas com trocas públicas.
ALTER TABLE users
    ADD COLUMN searchable boolean NOT NULL DEFAULT false,
    ADD COLUMN is_active boolean NOT NULL DEFAULT true;

-- Mesmo intervalo e ordenação byte a byte usados pelo cursor da busca.
CREATE INDEX users_discoverable_handle
    ON users (handle COLLATE "C") INCLUDE (id)
    WHERE searchable AND is_active;

-- A atualização da beta nunca deixa o cadastro em modo de convite.
UPDATE registration_policy SET mode = 'closed' WHERE singleton;
