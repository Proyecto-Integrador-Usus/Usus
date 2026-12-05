from app.core.exceptions import ConflictError, NotFoundError
from app.db.postgres import PostgresDatabase
from app.schemas.models import PaymentCreate, ReportCreate, ReviewCreate, ShipmentCreate


class OperationsRepository:
    """Repositorio para pagos, envíos, reseñas y reportes."""

    def __init__(self, db: PostgresDatabase) -> None:
        self._db = db

    @staticmethod
    def _require_renter(cur, user_id, data):
        cur.execute(
            "SELECT 1 FROM renta WHERE id_renta=%s AND zona=%s "
            "AND id_usuario=%s FOR UPDATE",
            (data.id_renta, data.zona, user_id),
        )
        if cur.fetchone() is None:
            raise NotFoundError("Renta no encontrada")

    def create_payment(self, user_id: int, data: PaymentCreate) -> dict:
        with self._db.transaction() as cur:
            self._require_renter(cur, user_id, data)
            cur.execute(
                """
                INSERT INTO pago (id_renta, zona, monto, metodo_pago, estado)
                VALUES (%s, %s, %s, %s, 'completado')
                RETURNING id_pago, id_renta, zona, monto,
                          metodo_pago, fecha_pago, estado
                """,
                (data.id_renta, data.zona, data.monto, data.metodo_pago),
            )
            return dict(cur.fetchone())

    def create_shipment(self, user, data: ShipmentCreate) -> dict:
        with self._db.transaction() as cur:
            cur.execute(
                "SELECT 1 FROM renta r JOIN articulo a USING(id_articulo,zona) "
                "WHERE r.id_renta=%s AND r.zona=%s "
                "AND (a.id_propietario=%s OR %s='administrador')",
                (data.id_renta, data.zona, user.user_id, user.role),
            )
            if cur.fetchone() is None:
                raise NotFoundError("Renta no encontrada")
            cur.execute(
                """
                INSERT INTO envio (id_renta, zona, tipo_envio, direccion, costo, estado)
                VALUES (%s, %s, %s, %s, %s, 'preparando')
                RETURNING id_envio, id_renta, zona, tipo_envio, direccion, costo, estado
                """,
                (data.id_renta, data.zona, data.tipo_envio, data.direccion, data.costo),
            )
            return dict(cur.fetchone())

    def create_review(self, user_id: int, data: ReviewCreate) -> dict:
        with self._db.transaction() as cur:
            self._require_renter(cur, user_id, data)
            cur.execute(
                """
                INSERT INTO resena (id_renta, zona, calificacion, comentario)
                VALUES (%s, %s, %s, %s)
                RETURNING id_resena, id_renta, zona, calificacion, comentario, fecha
                """,
                (data.id_renta, data.zona, data.calificacion, data.comentario),
            )
            return dict(cur.fetchone())

    def create_report(self, user_id: int, data: ReportCreate) -> dict:
        with self._db.transaction() as cur:
            self._require_renter(cur, user_id, data)
            cur.execute(
                """
                INSERT INTO reporte
                    (id_usuario,id_renta,zona,tipo,descripcion,solicitud)
                VALUES (%s,%s,%s,%s,%s,%s)
                ON CONFLICT (id_usuario,solicitud) DO UPDATE
                SET solicitud=EXCLUDED.solicitud
                WHERE (reporte.id_renta,reporte.zona,reporte.tipo,reporte.descripcion)
                    = (EXCLUDED.id_renta, EXCLUDED.zona, EXCLUDED.tipo,
                       EXCLUDED.descripcion)
                RETURNING id_reporte, id_usuario, id_renta, zona,
                          tipo, descripcion, fecha, estado
                """,
                (
                    user_id,
                    data.id_renta,
                    data.zona,
                    data.tipo,
                    data.descripcion,
                    data.solicitud,
                ),
            )
            row = cur.fetchone()
            if row is None:
                raise ConflictError("El folio corresponde a otro reporte")
            return dict(row)

    def my_payments(self, user_id: int) -> list[dict]:
        with self._db.transaction() as cur:
            cur.execute(
                "SELECT p.* FROM pago p JOIN renta r USING(id_renta,zona) "
                "WHERE r.id_usuario=%s ORDER BY p.id_pago",
                (user_id,),
            )
            return cur.fetchall()

    def my_shipments(self, user_id: int) -> list[dict]:
        with self._db.transaction() as cur:
            cur.execute(
                "SELECT e.*, (a.id_propietario=r.id_usuario) AS es_propietario "
                "FROM envio e JOIN renta r USING(id_renta,zona) "
                "JOIN articulo a ON (a.id_articulo,a.zona)=(r.id_articulo,r.zona) "
                "WHERE r.id_usuario=%s ORDER BY e.id_envio",
                (user_id,),
            )
            return cur.fetchall()

    def advance_shipment(
        self, shipment_id: int, user, target: str, guia_devolucion: str = ""
    ) -> dict:
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT e.estado, e.tipo_envio, r.estado AS renta, r.id_renta, r.zona,
                       r.id_usuario, a.id_propietario
                FROM envio e JOIN renta r USING(id_renta,zona)
                JOIN articulo a ON (a.id_articulo,a.zona)=(r.id_articulo,r.zona)
                WHERE e.id_envio=%s FOR UPDATE OF e,r
                """,
                (shipment_id,),
            )
            row = cur.fetchone()
            if row is None:
                raise NotFoundError("Envío no encontrado")
            is_owner = (
                user.role == "administrador" or user.user_id == row["id_propietario"]
            )
            is_renter = (
                user.role == "administrador" or user.user_id == row["id_usuario"]
            )
            client_targets = {"entregado", "devolucion_en_camino"}
            if not is_owner and (target not in client_targets or not is_renter):
                raise NotFoundError("Envío no encontrado")

            state = (
                row["renta"]
                if row["renta"] in ("cancelada", "finalizada")
                else row["estado"]
            )
            if state == target:
                return {"estado": target}

            allowed = {
                "preparando": {"en_camino", "listo_para_recoger"},
                "en_camino": {"entregado"},
                "listo_para_recoger": {"entregado"},
                "entregado": {"devolucion_en_camino", "finalizada"},
                "recolectado": {"devolucion_en_camino", "finalizada"},
                "devolucion_en_camino": {"devolucion_recibida", "finalizada"},
            }
            if target not in allowed.get(state, set()):
                raise ConflictError("El estado del envío cambió. Actualiza la renta.")

            new_envio_state = (
                "devolucion_recibida"
                if target in ("devolucion_recibida", "finalizada")
                else target
            )
            cur.execute(
                """
                UPDATE envio
                SET estado = %s,
                    fecha_envio = CASE
                        WHEN %s IN ('en_camino', 'listo_para_recoger')
                        THEN COALESCE(fecha_envio, NOW())
                        ELSE fecha_envio
                    END,
                    despachado_por = CASE
                        WHEN %s IN ('en_camino', 'listo_para_recoger')
                        THEN COALESCE(despachado_por, %s)
                        ELSE despachado_por
                    END,
                    fecha_entrega = CASE
                        WHEN %s = 'entregado' THEN COALESCE(fecha_entrega, NOW())
                        ELSE fecha_entrega
                    END,
                    recibido_por = CASE
                        WHEN %s = 'entregado' THEN COALESCE(recibido_por, %s)
                        ELSE recibido_por
                    END,
                    fecha_inicio_devolucion = CASE
                        WHEN %s = 'devolucion_en_camino'
                        THEN COALESCE(fecha_inicio_devolucion, NOW())
                        ELSE fecha_inicio_devolucion
                    END,
                    devolucion_iniciada_por = CASE
                        WHEN %s = 'devolucion_en_camino'
                        THEN COALESCE(devolucion_iniciada_por, %s)
                        ELSE devolucion_iniciada_por
                    END,
                    guia_devolucion = CASE
                        WHEN %s = 'devolucion_en_camino' AND %s <> ''
                        THEN %s
                        ELSE guia_devolucion
                    END,
                    fecha_devolucion_recibida = CASE
                        WHEN %s = 'devolucion_recibida'
                        THEN COALESCE(fecha_devolucion_recibida, NOW())
                        ELSE fecha_devolucion_recibida
                    END,
                    devolucion_confirmada_por = CASE
                        WHEN %s = 'devolucion_recibida'
                        THEN COALESCE(devolucion_confirmada_por, %s)
                        ELSE devolucion_confirmada_por
                    END
                WHERE id_envio = %s
                """,
                (
                    new_envio_state,
                    new_envio_state,
                    new_envio_state,
                    user.user_id,
                    new_envio_state,
                    new_envio_state,
                    user.user_id,
                    new_envio_state,
                    new_envio_state,
                    user.user_id,
                    new_envio_state,
                    guia_devolucion.strip(),
                    guia_devolucion.strip(),
                    new_envio_state,
                    new_envio_state,
                    user.user_id,
                    shipment_id,
                ),
            )
            if new_envio_state in ("entregado", "devolucion_recibida"):
                cur.execute(
                    "UPDATE renta SET estado=%s WHERE id_renta=%s AND zona=%s",
                    (
                        "en_curso"
                        if new_envio_state == "entregado"
                        else "finalizada",
                        row["id_renta"],
                        row["zona"],
                    ),
                )
            return {"estado": target, "envio_estado": new_envio_state}

    def product_reviews(self, product_id: int) -> list[dict]:
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT res.id_resena, res.calificacion, res.comentario, res.fecha,
                       up.nombre, up.apellido AS apellido_paterno
                FROM resena res
                JOIN renta r ON r.id_renta = res.id_renta AND r.zona = res.zona
                JOIN usuario_publico up ON up.id_usuario = res.id_usuario
                WHERE r.id_articulo = %s
                ORDER BY res.fecha DESC, res.id_resena DESC
                """,
                (product_id,),
            )
            return [dict(row) for row in cur.fetchall()]

    def owner_reports(self, owner_id: int) -> list[dict]:
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT rep.id_reporte, rep.id_renta, rep.zona, rep.tipo,
                       rep.descripcion, rep.fecha, rep.estado,
                       a.id_articulo, a.nombre AS articulo_titulo,
                       up.nombre AS reportante_nombre,
                       up.apellido AS reportante_apellido
                FROM reporte rep
                JOIN renta r ON r.id_renta = rep.id_renta AND r.zona = rep.zona
                JOIN articulo a ON a.id_articulo = r.id_articulo AND a.zona = r.zona
                JOIN usuario_publico up ON up.id_usuario = rep.id_usuario
                WHERE a.id_propietario = %s
                ORDER BY rep.fecha DESC, rep.id_reporte DESC
                """,
                (owner_id,),
            )
            return [dict(row) for row in cur.fetchall()]
