-- Una línea reservada por artículo y periodo. El folio permite reintentos.
ALTER TABLE renta ADD COLUMN IF NOT EXISTS cantidad integer NOT NULL DEFAULT 1 CHECK (cantidad > 0);
ALTER TABLE renta ADD COLUMN IF NOT EXISTS deposito_pactado numeric(12,2) NOT NULL DEFAULT 0;
ALTER TABLE envio ADD COLUMN IF NOT EXISTS zona_entrega varchar(15) CHECK (zona_entrega IN ('Norte','Centro','Sur'));
ALTER TABLE envio ADD COLUMN IF NOT EXISTS instrucciones text NOT NULL DEFAULT '';
ALTER TABLE reporte ADD COLUMN IF NOT EXISTS solicitud uuid;
CREATE UNIQUE INDEX IF NOT EXISTS idx_reporte_solicitud ON reporte(id_usuario, solicitud);
CREATE TABLE IF NOT EXISTS checkout (
    id_usuario bigint NOT NULL REFERENCES usuario_publico(id_usuario),
    solicitud uuid NOT NULL,
    huella text NOT NULL,
    rentas bigint[] NOT NULL DEFAULT '{}',
    PRIMARY KEY (id_usuario, solicitud)
);
GRANT SELECT, INSERT, UPDATE ON checkout TO usus_app_service;
