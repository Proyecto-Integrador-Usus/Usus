-- =============================================================================
-- Migración 008: Flujo completo de envío y devolución con trazabilidad
-- =============================================================================

ALTER TABLE envio DROP CONSTRAINT IF EXISTS envio_estado_check;
ALTER TABLE envio
    ADD CONSTRAINT envio_estado_check CHECK (
        estado IN (
            'preparando',
            'listo_para_recoger',
            'en_camino',
            'entregado',
            'recolectado',
            'devolucion_en_camino',
            'devolucion_recibida',
            'cancelado'
        )
    );

ALTER TABLE envio
    ADD COLUMN IF NOT EXISTS despachado_por BIGINT REFERENCES usuario_publico(id_usuario),
    ADD COLUMN IF NOT EXISTS recibido_por BIGINT REFERENCES usuario_publico(id_usuario),
    ADD COLUMN IF NOT EXISTS fecha_inicio_devolucion TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS devolucion_iniciada_por BIGINT REFERENCES usuario_publico(id_usuario),
    ADD COLUMN IF NOT EXISTS guia_devolucion TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS fecha_devolucion_recibida TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS devolucion_confirmada_por BIGINT REFERENCES usuario_publico(id_usuario);
