-- =============================================================================
-- USUS - Esquema Relacional PostgreSQL, Fragmentación, Funciones, Triggers y Seeds
-- Proyecto: Digitalización de "Renta de Mesas y Sillas Arriaga" (Aguascalientes)
-- Arquitectura: CP/EC (Consistencia fuerte ACID), 3 nodos (Norte, Centro, Sur)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. ROLES DE BASE DE DATOS (Mínimo privilegio)
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'usus_admin') THEN
        CREATE ROLE usus_admin WITH LOGIN PASSWORD 'usus_admin_dev_pass' CREATEDB CREATEROLE;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'usus_app_service') THEN
        CREATE ROLE usus_app_service WITH LOGIN PASSWORD 'usus_app_dev_pass' NOSUPERUSER NOCREATEDB NOCREATEROLE;
    END IF;
END
$$;

-- -----------------------------------------------------------------------------
-- 2. CATÁLOGOS REPLICADOS (Replicación completa en todos los nodos)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS rol (
    id_rol      SMALLSERIAL PRIMARY KEY,
    nombre_rol  VARCHAR(30) NOT NULL UNIQUE,
    descripcion TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS categoria (
    id_categoria SMALLSERIAL PRIMARY KEY,
    slug         VARCHAR(30) NOT NULL UNIQUE,
    nombre       VARCHAR(60) NOT NULL UNIQUE,
    descripcion  TEXT NOT NULL DEFAULT ''
);

-- -----------------------------------------------------------------------------
-- 3. FRAGMENTACIÓN VERTICAL DE USUARIO
--    - usuario_publico: datos operativos y de perfil
--    - usuario_privado: credenciales y datos sensibles (PII)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS usuario_publico (
    id_usuario     BIGSERIAL PRIMARY KEY,
    id_rol         SMALLINT NOT NULL REFERENCES rol(id_rol),
    nombre         VARCHAR(80) NOT NULL,
    apellido       VARCHAR(80) NOT NULL,
    zona           VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    fecha_registro TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS usuario_privado (
    id_usuario       BIGINT PRIMARY KEY REFERENCES usuario_publico(id_usuario) ON DELETE CASCADE,
    correo           VARCHAR(150) NOT NULL UNIQUE,
    telefono         VARCHAR(25) NOT NULL,
    direccion        TEXT NOT NULL DEFAULT '',
    contrasena_hash  TEXT NOT NULL,
    telefono_cifrado BYTEA
);

-- Vista de reconstrucción completa (solo para backend/admin)
CREATE OR REPLACE VIEW usuario AS
SELECT
    pub.id_usuario,
    pub.id_rol,
    pub.nombre,
    pub.apellido,
    pub.zona,
    priv.correo,
    priv.telefono,
    priv.direccion,
    priv.contrasena_hash,
    pub.fecha_registro
FROM usuario_publico pub
JOIN usuario_privado priv ON priv.id_usuario = pub.id_usuario;

-- Vista con enmascaramiento de datos sensibles (para reportes/soporte)
CREATE OR REPLACE VIEW v_usuario_enmascarado AS
SELECT
    pub.id_usuario,
    r.nombre_rol AS rol,
    pub.nombre,
    pub.apellido,
    pub.zona,
    CONCAT(LEFT(priv.correo, 2), '***@', SPLIT_PART(priv.correo, '@', 2)) AS correo_enmascarado,
    CONCAT('******', RIGHT(priv.telefono, 4)) AS telefono_enmascarado,
    pub.fecha_registro
FROM usuario_publico pub
JOIN usuario_privado priv ON priv.id_usuario = pub.id_usuario
JOIN rol r ON r.id_rol = pub.id_rol;

-- -----------------------------------------------------------------------------
-- 4. FRAGMENTACIÓN HORIZONTAL PRIMARIA POR ZONA (Norte, Centro, Sur)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS articulo_imagen (
    hash_sha256 CHAR(64) PRIMARY KEY,
    contenido BYTEA NOT NULL
);

CREATE TABLE IF NOT EXISTS articulo (
    id_articulo    BIGSERIAL,
    id_propietario BIGINT NOT NULL REFERENCES usuario_publico(id_usuario),
    id_categoria   SMALLINT NOT NULL REFERENCES categoria(id_categoria),
    zona           VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    ubicacion      VARCHAR(150) NOT NULL,
    nombre         VARCHAR(120) NOT NULL,
    descripcion    TEXT NOT NULL DEFAULT '',
    precio_dia     NUMERIC(10, 2) NOT NULL CHECK (precio_dia > 0),
    deposito       NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (deposito >= 0),
    estado         VARCHAR(40) NOT NULL DEFAULT 'Buen estado',
    disponible     BOOLEAN NOT NULL DEFAULT TRUE,
    eliminado_en   TIMESTAMPTZ,
    es_popular     BOOLEAN NOT NULL DEFAULT FALSE,
    image_url      TEXT NOT NULL DEFAULT '',
    image_urls     TEXT[] NOT NULL DEFAULT '{}',
    fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id_articulo, zona)
) PARTITION BY LIST (zona);

CREATE TABLE IF NOT EXISTS articulo_norte  PARTITION OF articulo FOR VALUES IN ('Norte');
CREATE TABLE IF NOT EXISTS articulo_centro PARTITION OF articulo FOR VALUES IN ('Centro');
CREATE TABLE IF NOT EXISTS articulo_sur    PARTITION OF articulo FOR VALUES IN ('Sur');

-- Un punto de recolección solo se comparte por decisión del propietario.
ALTER TABLE articulo ADD COLUMN IF NOT EXISTS punto_recoleccion text NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS renta (
    id_renta           BIGSERIAL,
    id_usuario         BIGINT NOT NULL REFERENCES usuario_publico(id_usuario),
    id_articulo        BIGINT NOT NULL,
    zona               VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    fecha_inicio       DATE NOT NULL,
    fecha_fin          DATE NOT NULL,
    precio_dia_pactado NUMERIC(10, 2) NOT NULL CHECK (precio_dia_pactado > 0),
    monto_total        NUMERIC(12, 2) NOT NULL CHECK (monto_total >= 0),
    estado             VARCHAR(25) NOT NULL DEFAULT 'pendiente'
                       CHECK (estado IN ('pendiente', 'confirmada', 'en_curso', 'finalizada', 'cancelada')),
    fecha_registro     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (fecha_fin >= fecha_inicio),
    PRIMARY KEY (id_renta, zona),
    FOREIGN KEY (id_articulo, zona) REFERENCES articulo(id_articulo, zona)
) PARTITION BY LIST (zona);

CREATE TABLE IF NOT EXISTS renta_norte  PARTITION OF renta FOR VALUES IN ('Norte');
CREATE TABLE IF NOT EXISTS renta_centro PARTITION OF renta FOR VALUES IN ('Centro');
CREATE TABLE IF NOT EXISTS renta_sur    PARTITION OF renta FOR VALUES IN ('Sur');

-- -----------------------------------------------------------------------------
-- 5. TABLAS OPERATIVAS DE PAGO, ENVÍO, RESEÑA, REPORTE Y AUDITORÍA
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pago (
    id_pago     BIGSERIAL PRIMARY KEY,
    id_renta    BIGINT NOT NULL,
    zona        VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    monto       NUMERIC(12, 2) NOT NULL CHECK (monto > 0),
    metodo_pago VARCHAR(30) NOT NULL CHECK (metodo_pago IN ('tarjeta', 'spei', 'efectivo', 'oxxo')),
    fecha_pago  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    estado      VARCHAR(25) NOT NULL DEFAULT 'completado'
                CHECK (estado IN ('pendiente', 'completado', 'rechazado', 'reembolsado')),
    FOREIGN KEY (id_renta, zona) REFERENCES renta(id_renta, zona)
);

CREATE TABLE IF NOT EXISTS envio (
    id_envio      BIGSERIAL PRIMARY KEY,
    id_renta      BIGINT NOT NULL,
    zona          VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    tipo_envio    VARCHAR(30) NOT NULL CHECK (tipo_envio IN ('domicilio', 'recoleccion_sucursal')),
    direccion     TEXT NOT NULL,
    costo         NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (costo >= 0),
    fecha_envio               TIMESTAMPTZ,
    fecha_entrega             TIMESTAMPTZ,
    despachado_por            BIGINT REFERENCES usuario_publico(id_usuario),
    recibido_por              BIGINT REFERENCES usuario_publico(id_usuario),
    fecha_inicio_devolucion   TIMESTAMPTZ,
    devolucion_iniciada_por   BIGINT REFERENCES usuario_publico(id_usuario),
    guia_devolucion           TEXT NOT NULL DEFAULT '',
    fecha_devolucion_recibida TIMESTAMPTZ,
    devolucion_confirmada_por BIGINT REFERENCES usuario_publico(id_usuario),
    estado                    VARCHAR(30) NOT NULL DEFAULT 'preparando'
                              CHECK (estado IN (
                                  'preparando',
                                  'listo_para_recoger',
                                  'en_camino',
                                  'entregado',
                                  'recolectado',
                                  'devolucion_en_camino',
                                  'devolucion_recibida',
                                  'cancelado'
                              )),
    FOREIGN KEY (id_renta, zona) REFERENCES renta(id_renta, zona)
);

CREATE TABLE IF NOT EXISTS resena (
    id_resena    BIGSERIAL PRIMARY KEY,
    id_renta     BIGINT NOT NULL,
    zona         VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    calificacion SMALLINT NOT NULL CHECK (calificacion BETWEEN 1 AND 5),
    comentario   TEXT NOT NULL DEFAULT '',
    fecha        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (id_renta, zona),
    FOREIGN KEY (id_renta, zona) REFERENCES renta(id_renta, zona)
);

CREATE TABLE IF NOT EXISTS reporte (
    id_reporte  BIGSERIAL PRIMARY KEY,
    id_usuario  BIGINT NOT NULL REFERENCES usuario_publico(id_usuario),
    id_renta    BIGINT NOT NULL,
    zona        VARCHAR(15) NOT NULL CHECK (zona IN ('Norte', 'Centro', 'Sur')),
    tipo        VARCHAR(40) NOT NULL CHECK (tipo IN ('dano_articulo', 'retraso_entrega', 'cobro_indebido', 'otro')),
    descripcion TEXT NOT NULL,
    fecha       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    estado      VARCHAR(25) NOT NULL DEFAULT 'abierto'
                CHECK (estado IN ('abierto', 'en_revision', 'resuelto', 'cerrado')),
    FOREIGN KEY (id_renta, zona) REFERENCES renta(id_renta, zona)
);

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

CREATE TABLE IF NOT EXISTS auditoria_renta (
    id_auditoria    BIGSERIAL PRIMARY KEY,
    id_renta        BIGINT NOT NULL,
    zona            VARCHAR(15) NOT NULL,
    estado_anterior VARCHAR(25),
    estado_nuevo    VARCHAR(25) NOT NULL,
    cambiado_por    TEXT NOT NULL DEFAULT CURRENT_USER,
    fecha_cambio    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- -----------------------------------------------------------------------------
-- 6. DIRECTORIO DE FRAGMENTOS (Transparencia de ubicación)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS directorio_fragmentos (
    id_fragmento       SERIAL PRIMARY KEY,
    nombre_fragmento   VARCHAR(60) NOT NULL UNIQUE,
    tabla_base         VARCHAR(40) NOT NULL,
    tipo_fragmentacion VARCHAR(30) NOT NULL,
    predicado          TEXT NOT NULL,
    nodo_primario      VARCHAR(50) NOT NULL,
    ubicacion_fisica   VARCHAR(80) NOT NULL
);

-- -----------------------------------------------------------------------------
-- 7. ÍNDICES DE RENDIMIENTO
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_usuario_privado_correo ON usuario_privado(correo);
CREATE INDEX IF NOT EXISTS idx_articulo_categoria_disp ON articulo(id_categoria, disponible);
CREATE INDEX IF NOT EXISTS idx_articulo_propietario ON articulo(id_propietario);
CREATE INDEX IF NOT EXISTS idx_renta_articulo_fechas ON renta(id_articulo, fecha_inicio, fecha_fin);
CREATE INDEX IF NOT EXISTS idx_renta_usuario_estado ON renta(id_usuario, estado);
CREATE INDEX IF NOT EXISTS idx_pago_renta ON pago(id_renta, zona);
CREATE INDEX IF NOT EXISTS idx_envio_renta ON envio(id_renta, zona);
CREATE INDEX IF NOT EXISTS idx_reporte_estado ON reporte(estado);

-- -----------------------------------------------------------------------------
-- 8. FUNCIONES SQL (6 funciones)
-- -----------------------------------------------------------------------------

-- 1) Días inclusivos de renta (mínimo 1 día)
CREATE OR REPLACE FUNCTION fn_calcular_dias(p_inicio DATE, p_fin DATE)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_fin < p_inicio THEN
        RAISE EXCEPTION 'La fecha de fin (%) no puede ser anterior a la fecha de inicio (%)', p_fin, p_inicio;
    END IF;
    RETURN (p_fin - p_inicio) + 1;
END;
$$;

-- 2) Monto total por periodo
CREATE OR REPLACE FUNCTION fn_calcular_monto(p_precio_dia NUMERIC, p_inicio DATE, p_fin DATE)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_precio_dia <= 0 THEN
        RAISE EXCEPTION 'El precio por día debe ser mayor a 0';
    END IF;
    RETURN ROUND(p_precio_dia * fn_calcular_dias(p_inicio, p_fin), 2);
END;
$$;

-- 3) Saldo pendiente de una renta (monto_total - pagos completados)
CREATE OR REPLACE FUNCTION fn_saldo_pendiente(p_id_renta BIGINT)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total  NUMERIC(12, 2);
    v_pagado NUMERIC(12, 2);
BEGIN
    SELECT monto_total INTO v_total
    FROM renta
    WHERE id_renta = p_id_renta
    LIMIT 1;

    IF v_total IS NULL THEN
        RAISE EXCEPTION 'No existe la renta con id %', p_id_renta;
    END IF;

    SELECT COALESCE(SUM(monto), 0) INTO v_pagado
    FROM pago
    WHERE id_renta = p_id_renta AND estado = 'completado';

    RETURN GREATEST(v_total - v_pagado, 0);
END;
$$;

-- 4) Promedio de calificación de un artículo
CREATE OR REPLACE FUNCTION fn_promedio_calificacion(p_id_articulo BIGINT)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_promedio NUMERIC(3, 2);
BEGIN
    SELECT COALESCE(ROUND(AVG(res.calificacion)::NUMERIC, 2), 0.00)
    INTO v_promedio
    FROM resena res
    JOIN renta r ON r.id_renta = res.id_renta AND r.zona = res.zona
    WHERE r.id_articulo = p_id_articulo;

    RETURN v_promedio;
END;
$$;

-- 5) Disponibilidad real de un artículo en un rango inclusivo de fechas
CREATE OR REPLACE FUNCTION fn_articulo_disponible(p_id_articulo BIGINT, p_inicio DATE, p_fin DATE)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_disponible BOOLEAN;
    v_traslape   BOOLEAN;
BEGIN
    IF p_fin < p_inicio THEN
        RETURN FALSE;
    END IF;

    SELECT disponible INTO v_disponible
    FROM articulo
    WHERE id_articulo = p_id_articulo
    LIMIT 1;

    IF v_disponible IS NOT TRUE THEN
        RETURN FALSE;
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM renta r
        WHERE r.id_articulo = p_id_articulo
          AND r.estado IN ('pendiente', 'confirmada', 'en_curso')
          AND daterange(r.fecha_inicio, r.fecha_fin, '[]') && daterange(p_inicio, p_fin, '[]')
    ) INTO v_traslape;

    RETURN NOT v_traslape;
END;
$$;

-- 6) Ingresos totales de un propietario en un rango opcional
CREATE OR REPLACE FUNCTION fn_ingresos_propietario(
    p_id_propietario BIGINT,
    p_inicio DATE DEFAULT NULL,
    p_fin DATE DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_ingresos NUMERIC(14, 2);
BEGIN
    SELECT COALESCE(SUM(p.monto), 0.00)
    INTO v_ingresos
    FROM pago p
    JOIN renta r ON r.id_renta = p.id_renta AND r.zona = p.zona
    JOIN articulo a ON a.id_articulo = r.id_articulo AND a.zona = r.zona
    WHERE a.id_propietario = p_id_propietario
      AND p.estado = 'completado'
      AND (p_inicio IS NULL OR p.fecha_pago::DATE >= p_inicio)
      AND (p_fin IS NULL OR p.fecha_pago::DATE <= p_fin);

    RETURN v_ingresos;
END;
$$;

-- -----------------------------------------------------------------------------
-- 9. TRIGGERS SQL (7 triggers)
-- -----------------------------------------------------------------------------

-- Trigger 1: Normalización de datos de usuario (correo en minúsculas, trim)
CREATE OR REPLACE FUNCTION fn_trg_usuario_normalizar_pub()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.nombre   := BTRIM(NEW.nombre);
    NEW.apellido := BTRIM(NEW.apellido);
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fn_trg_usuario_normalizar_priv()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.correo   := LOWER(BTRIM(NEW.correo));
    NEW.telefono := BTRIM(NEW.telefono);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_usuario_normalizar ON usuario_privado;
CREATE TRIGGER trg_usuario_normalizar
BEFORE INSERT OR UPDATE ON usuario_privado
FOR EACH ROW EXECUTE FUNCTION fn_trg_usuario_normalizar_priv();

DROP TRIGGER IF EXISTS trg_usuario_publico_normalizar ON usuario_publico;
CREATE TRIGGER trg_usuario_publico_normalizar
BEFORE INSERT OR UPDATE ON usuario_publico
FOR EACH ROW EXECUTE FUNCTION fn_trg_usuario_normalizar_pub();

-- Trigger 2: Evitar sobreventa / doble renta y calcular monto_total
CREATE OR REPLACE FUNCTION fn_trg_renta_disponibilidad()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF NOT fn_articulo_disponible(NEW.id_articulo, NEW.fecha_inicio, NEW.fecha_fin) THEN
        RAISE EXCEPTION 'El artículo % no está disponible del % al % (posible sobreventa)',
            NEW.id_articulo, NEW.fecha_inicio, NEW.fecha_fin;
    END IF;

    IF NEW.monto_total IS NULL OR NEW.monto_total = 0 THEN
        NEW.monto_total := fn_calcular_monto(NEW.precio_dia_pactado, NEW.fecha_inicio, NEW.fecha_fin);
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_renta_disponibilidad ON renta;
CREATE TRIGGER trg_renta_disponibilidad
BEFORE INSERT ON renta
FOR EACH ROW EXECUTE FUNCTION fn_trg_renta_disponibilidad();

-- Trigger 3: Bloquear reapertura de rentas finalizadas o canceladas
CREATE OR REPLACE FUNCTION fn_trg_renta_bloquear_reapertura()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.estado IN ('finalizada', 'cancelada') AND NEW.estado IS DISTINCT FROM OLD.estado THEN
        RAISE EXCEPTION 'No se puede cambiar el estado de una renta % (estado actual: %)',
            OLD.id_renta, OLD.estado;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_renta_bloquear_reapertura ON renta;
CREATE TRIGGER trg_renta_bloquear_reapertura
BEFORE UPDATE ON renta
FOR EACH ROW EXECUTE FUNCTION fn_trg_renta_bloquear_reapertura();

-- Trigger 4: Auditar cambios de estado en auditoria_renta
CREATE OR REPLACE FUNCTION fn_trg_renta_auditar()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO auditoria_renta (id_renta, zona, estado_anterior, estado_nuevo)
        VALUES (NEW.id_renta, NEW.zona, NULL, NEW.estado);
    ELSIF TG_OP = 'UPDATE' AND OLD.estado IS DISTINCT FROM NEW.estado THEN
        INSERT INTO auditoria_renta (id_renta, zona, estado_anterior, estado_nuevo)
        VALUES (NEW.id_renta, NEW.zona, OLD.estado, NEW.estado);
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_renta_auditar ON renta;
CREATE TRIGGER trg_renta_auditar
AFTER INSERT OR UPDATE ON renta
FOR EACH ROW EXECUTE FUNCTION fn_trg_renta_auditar();

-- Trigger 5: Validar que el pago no exceda el saldo pendiente
CREATE OR REPLACE FUNCTION fn_trg_pago_validar()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_saldo NUMERIC(12, 2);
BEGIN
    IF NEW.estado = 'completado' THEN
        v_saldo := fn_saldo_pendiente(NEW.id_renta);
        IF TG_OP = 'UPDATE' AND OLD.estado = 'completado' THEN
            v_saldo := v_saldo + OLD.monto;
        END IF;
        IF NEW.monto > v_saldo THEN
            RAISE EXCEPTION 'El pago ($%) excede el saldo pendiente ($%) de la renta %',
                NEW.monto, v_saldo, NEW.id_renta;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_pago_validar ON pago;
CREATE TRIGGER trg_pago_validar
BEFORE INSERT OR UPDATE ON pago
FOR EACH ROW EXECUTE FUNCTION fn_trg_pago_validar();

-- Trigger 6: Validar que la reseña corresponda a una renta finalizada
CREATE OR REPLACE FUNCTION fn_trg_resena_validar()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_estado VARCHAR(25);
BEGIN
    SELECT estado INTO v_estado
    FROM renta
    WHERE id_renta = NEW.id_renta AND zona = NEW.zona;

    IF v_estado IS NULL THEN
        RAISE EXCEPTION 'La renta % no existe en zona %', NEW.id_renta, NEW.zona;
    END IF;

    IF v_estado <> 'finalizada' THEN
        RAISE EXCEPTION 'Solo se pueden reseñar rentas finalizadas (estado actual: %)', v_estado;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_resena_validar ON resena;
CREATE TRIGGER trg_resena_validar
BEFORE INSERT ON resena
FOR EACH ROW EXECUTE FUNCTION fn_trg_resena_validar();

-- Trigger 7: Proteger borrado físico de artículos con rentas asociadas
CREATE OR REPLACE FUNCTION fn_trg_articulo_proteger_borrado()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM renta WHERE id_articulo = OLD.id_articulo AND zona = OLD.zona
    ) THEN
        RAISE EXCEPTION 'No se puede eliminar el artículo % porque tiene rentas asociadas; desactívelo con disponible = FALSE',
            OLD.id_articulo;
    END IF;
    RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS trg_articulo_proteger_borrado ON articulo;
CREATE TRIGGER trg_articulo_proteger_borrado
BEFORE DELETE ON articulo
FOR EACH ROW EXECUTE FUNCTION fn_trg_articulo_proteger_borrado();

-- -----------------------------------------------------------------------------
-- 9B. PROCEDIMIENTOS ALMACENADOS (2 procedimientos)
-- -----------------------------------------------------------------------------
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
    WHERE id_articulo = p_id_articulo AND zona = p_zona;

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

-- -----------------------------------------------------------------------------
-- 10. PERMISOS PARA ROLES
-- -----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO usus_app_service;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO usus_app_service;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO usus_app_service;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO usus_app_service;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO usus_app_service;
REVOKE DELETE ON auditoria_renta FROM usus_app_service;

-- -----------------------------------------------------------------------------
-- 11. SEEDS INICIALES (Aguascalientes)
-- -----------------------------------------------------------------------------
INSERT INTO rol (nombre_rol, descripcion) VALUES
    ('arrendatario', 'Usuario que busca y renta artículos temporalmente'),
    ('arrendador', 'Propietario que publica artículos y gestiona entregas'),
    ('administrador', 'Administrador de plataforma y auditoría')
ON CONFLICT (nombre_rol) DO NOTHING;

INSERT INTO categoria (slug, nombre, descripcion) VALUES
    ('party', 'Fiestas y eventos', 'Mesas, sillas, tablones, lonas y mobiliario para eventos'),
    ('construction', 'Construcción', 'Andamios, revolvedoras, escaleras y maquinaria ligera'),
    ('plumbing', 'Plomería', 'Bombas, llaves stilson, termofusoras y equipo hidráulico'),
    ('gardening', 'Jardinería', 'Podadoras, desbrozadoras y herramientas de jardín'),
    ('audio', 'Audio y video', 'Bocinas, micrófonos, proyectores e iluminación'),
    ('tools', 'Herramientas', 'Taladros, rotomartillos, plantas de luz y compresores'),
    ('other', 'Otros', 'Artículos generales que no encajan en otras categorías')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO directorio_fragmentos (
    nombre_fragmento, tabla_base, tipo_fragmentacion, predicado, nodo_primario, ubicacion_fisica
) VALUES
    ('rol', 'rol', 'Replicación completa', 'TRUE', 'N2 - Zona Centro', 'Todos los nodos (N1, N2, N3)'),
    ('categoria', 'categoria', 'Replicación completa', 'TRUE', 'N2 - Zona Centro', 'Todos los nodos (N1, N2, N3)'),
    ('usuario_publico', 'usuario', 'Vertical (pública)', 'Columnas de perfil y zona', 'N2 - Zona Centro', 'Clúster Patroni (N1, N2, N3)'),
    ('usuario_privado', 'usuario', 'Vertical (sensible)', 'Correo, teléfono, dirección, hash', 'N2 - Zona Centro', 'Clúster Patroni (N1, N2, N3)'),
    ('articulo_norte', 'articulo', 'Horizontal primaria', 'zona = ''Norte''', 'N1 - Zona Norte', 'PC Juan (Docker N1)'),
    ('articulo_centro', 'articulo', 'Horizontal primaria', 'zona = ''Centro''', 'N2 - Zona Centro', 'PC Juan (Docker N2)'),
    ('articulo_sur', 'articulo', 'Horizontal primaria', 'zona = ''Sur''', 'N3 - Zona Sur', 'PC Omar (Docker N3)'),
    ('renta_norte', 'renta', 'Horizontal derivada', 'zona = ''Norte''', 'N1 - Zona Norte', 'PC Juan (Docker N1)'),
    ('renta_centro', 'renta', 'Horizontal derivada', 'zona = ''Centro''', 'N2 - Zona Centro', 'PC Juan (Docker N2)'),
    ('renta_sur', 'renta', 'Horizontal derivada', 'zona = ''Sur''', 'N3 - Zona Sur', 'PC Omar (Docker N3)')
ON CONFLICT (nombre_fragmento) DO NOTHING;

-- Usuarios iniciales (solo si la tabla está vacía)
DO $$
DECLARE
    v_rol_admin       SMALLINT;
    v_rol_arrendador  SMALLINT;
    v_rol_arrendatario SMALLINT;
    v_id_juan         BIGINT;
    v_id_omar         BIGINT;
    v_id_cliente      BIGINT;
    v_cat_party       SMALLINT;
    v_cat_audio       SMALLINT;
    v_cat_tools       SMALLINT;
    v_cat_garden      SMALLINT;
    v_art_tablones    BIGINT;
    v_renta_demo      BIGINT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM usuario_publico) THEN
        SELECT id_rol INTO v_rol_admin FROM rol WHERE nombre_rol = 'administrador';
        SELECT id_rol INTO v_rol_arrendador FROM rol WHERE nombre_rol = 'arrendador';
        SELECT id_rol INTO v_rol_arrendatario FROM rol WHERE nombre_rol = 'arrendatario';

        INSERT INTO usuario_publico (id_rol, nombre, apellido, zona)
        VALUES (v_rol_arrendador, 'Juan Daniel', 'Arriaga Vera', 'Centro')
        RETURNING id_usuario INTO v_id_juan;

        INSERT INTO usuario_privado (id_usuario, correo, telefono, direccion, contrasena_hash)
        VALUES (v_id_juan, 'juan.arriaga@usus.mx', '4491234567', 'Calle Nieto 412, Zona Centro, Aguascalientes', '$argon2id$demo$hash_juan');

        INSERT INTO usuario_publico (id_rol, nombre, apellido, zona)
        VALUES (v_rol_admin, 'Omar', 'Romero López', 'Sur')
        RETURNING id_usuario INTO v_id_omar;

        INSERT INTO usuario_privado (id_usuario, correo, telefono, direccion, contrasena_hash)
        VALUES (v_id_omar, 'omar.romero@usus.mx', '4497654321', 'Av. Siglo XXI Sur 890, Pilar Blanco, Aguascalientes', '$argon2id$demo$hash_omar');

        INSERT INTO usuario_publico (id_rol, nombre, apellido, zona)
        VALUES (v_rol_arrendatario, 'Sofía', 'Martínez', 'Norte')
        RETURNING id_usuario INTO v_id_cliente;

        INSERT INTO usuario_privado (id_usuario, correo, telefono, direccion, contrasena_hash)
        VALUES (v_id_cliente, 'sofia.martinez@correo.mx', '4495550199', 'Av. Independencia 1200, Bosques del Prado Norte, Aguascalientes', '$argon2id$demo$hash_sofia');

        SELECT id_categoria INTO v_cat_party FROM categoria WHERE slug = 'party';
        SELECT id_categoria INTO v_cat_audio FROM categoria WHERE slug = 'audio';
        SELECT id_categoria INTO v_cat_tools FROM categoria WHERE slug = 'tools';
        SELECT id_categoria INTO v_cat_garden FROM categoria WHERE slug = 'gardening';

        -- Artículos distribuidos en las 3 zonas de Aguascalientes
        INSERT INTO articulo (id_propietario, id_categoria, zona, ubicacion, nombre, descripcion, precio_dia, deposito, estado, disponible, es_popular)
        VALUES
            (v_id_juan, v_cat_party, 'Centro', 'Zona Centro, Aguascalientes', 'Paquete 10 Sillas Plegables + Tablón', 'Mobiliario reforzado para fiestas y reuniones familiares en Aguascalientes.', 250.00, 300.00, 'Excelente', TRUE, TRUE)
        RETURNING id_articulo INTO v_art_tablones;

        INSERT INTO articulo (id_propietario, id_categoria, zona, ubicacion, nombre, descripcion, precio_dia, deposito, estado, disponible, es_popular)
        VALUES
            (v_id_juan, v_cat_party, 'Norte', 'Bosques del Prado Norte, Ags.', 'Carpa 6x4m Impermeable con Iluminación', 'Incluye instalación básica en zona norte y centro de Aguascalientes.', 850.00, 1000.00, 'Buen estado', TRUE, TRUE),
            (v_id_juan, v_cat_audio, 'Centro', 'Col. Altavista, Ags.', 'Bocina Amplificada 15" + 2 Micrófonos', 'Ideal para eventos de hasta 80 personas, incluye tripié y cables.', 420.00, 500.00, 'Excelente', TRUE, TRUE),
            (v_id_omar, v_cat_tools, 'Sur', 'Pilar Blanco, Ags.', 'Rotomartillo Industrial SDS Plus', 'Con juego de brocas para concreto y estuche rígido.', 310.00, 600.00, 'Buen estado', TRUE, FALSE),
            (v_id_omar, v_cat_garden, 'Sur', 'Jardines de la Asunción, Ags.', 'Podadora de Césped a Gasolina 20"', 'Tanque lleno incluido para mantenimiento de jardines.', 380.00, 500.00, 'Buen estado', TRUE, FALSE);

        -- Renta histórica finalizada + pago + envío + reseña
        INSERT INTO renta (id_usuario, id_articulo, zona, fecha_inicio, fecha_fin, precio_dia_pactado, monto_total, estado)
        VALUES (v_id_cliente, v_art_tablones, 'Centro', CURRENT_DATE - 10, CURRENT_DATE - 8, 250.00, 750.00, 'finalizada')
        RETURNING id_renta INTO v_renta_demo;

        INSERT INTO pago (id_renta, zona, monto, metodo_pago, estado)
        VALUES (v_renta_demo, 'Centro', 750.00, 'spei', 'completado');

        INSERT INTO envio (id_renta, zona, tipo_envio, direccion, costo, fecha_envio, fecha_entrega, estado)
        VALUES (v_renta_demo, 'Centro', 'domicilio', 'Av. Independencia 1200, Bosques del Prado Norte, Ags.', 80.00, NOW() - INTERVAL '10 days', NOW() - INTERVAL '10 days', 'entregado');

        INSERT INTO resena (id_renta, zona, calificacion, comentario)
        VALUES (v_renta_demo, 'Centro', 5, 'Sillas y tablón muy limpios, entrega puntual en Aguascalientes.');
    END IF;
END
$$;

COMMIT;
