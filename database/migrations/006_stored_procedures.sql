-- =============================================================================
-- Migración 006: Procedimientos Almacenados (CREATE OR REPLACE PROCEDURE)
-- =============================================================================

CREATE OR REPLACE PROCEDURE sp_registrar_renta_completa(
    IN p_id_usuario BIGINT,
    IN p_id_articulo BIGINT,
    IN p_zona VARCHAR(15),
    IN p_fecha_inicio DATE,
    IN p_fecha_fin DATE,
    IN p_metodo_pago VARCHAR(30),
    IN p_tipo_envio VARCHAR(30),
    IN p_direccion TEXT,
    IN p_costo_envio NUMERIC(10, 2) DEFAULT 0.00,
    INOUT p_id_renta BIGINT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_precio_dia  NUMERIC(10, 2);
    v_monto_total NUMERIC(12, 2);
BEGIN
    SELECT precio_dia INTO v_precio_dia
    FROM articulo
    WHERE id_articulo = p_id_articulo AND zona = p_zona AND eliminado_en IS NULL;

    IF v_precio_dia IS NULL THEN
        RAISE EXCEPTION 'Artículo % no encontrado en zona %', p_id_articulo, p_zona;
    END IF;

    v_monto_total := fn_calcular_monto(v_precio_dia, p_fecha_inicio, p_fecha_fin);

    INSERT INTO renta (
        id_usuario, id_articulo, zona, fecha_inicio, fecha_fin,
        precio_dia_pactado, monto_total, estado
    )
    VALUES (
        p_id_usuario, p_id_articulo, p_zona, p_fecha_inicio, p_fecha_fin,
        v_precio_dia, v_monto_total, 'pendiente'
    )
    RETURNING id_renta INTO p_id_renta;

    INSERT INTO pago (id_renta, zona, monto, metodo_pago, estado)
    VALUES (p_id_renta, p_zona, v_monto_total, p_metodo_pago, 'completado');

    INSERT INTO envio (id_renta, zona, tipo_envio, direccion, costo, estado)
    VALUES (p_id_renta, p_zona, p_tipo_envio, p_direccion, COALESCE(p_costo_envio, 0.00), 'preparando');

    UPDATE renta
    SET estado = 'confirmada'
    WHERE id_renta = p_id_renta AND zona = p_zona;
END;
$$;

CREATE OR REPLACE PROCEDURE sp_finalizar_renta(
    IN p_id_renta BIGINT,
    IN p_zona VARCHAR(15)
)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE renta
    SET estado = 'finalizada'
    WHERE id_renta = p_id_renta AND zona = p_zona;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se encontró la renta % en zona %', p_id_renta, p_zona;
    END IF;

    UPDATE envio
    SET estado = 'entregado',
        fecha_entrega = COALESCE(fecha_entrega, NOW())
    WHERE id_renta = p_id_renta AND zona = p_zona AND estado IN ('preparando', 'en_camino');
END;
$$;

GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO usus_app_service;
