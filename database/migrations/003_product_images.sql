CREATE TABLE IF NOT EXISTS articulo_imagen (
    hash_sha256 CHAR(64) PRIMARY KEY,
    contenido BYTEA NOT NULL
);
GRANT SELECT, INSERT ON articulo_imagen TO usus_app_service;
