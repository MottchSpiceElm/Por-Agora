-- Ordenação byte a byte para prefixos e cursores independentes do locale.
CREATE INDEX users_handle_search ON users (handle COLLATE "C");
