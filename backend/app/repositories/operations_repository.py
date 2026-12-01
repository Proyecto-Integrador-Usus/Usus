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

    def advance_shipment(self, shipment_id, user, target):
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT e.estado, r.estado AS renta, r.id_renta, r.zona,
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
            seller = (
                user.role == "administrador" or user.user_id == row["id_propietario"]
            )
            if not seller and (
                target != "entregado" or user.user_id != row["id_usuario"]
            ):
                raise NotFoundError("Envío no encontrado")
            state = (
                row["renta"]
                if row["renta"] in ("cancelada", "finalizada")
                else row["estado"]
            )
            if state == target:
                return {"estado": target}
            if {
                "preparando": "en_camino",
                "en_camino": "entregado",
                "entregado": "finalizada",
                "recolectado": "finalizada",
            }.get(state) != target:
                raise ConflictError("El estado del envío cambió. Actualiza la renta.")
            if target != "finalizada":
                cur.execute(
                    "UPDATE envio SET estado=%s, "
                    "fecha_envio=COALESCE(fecha_envio,NOW()), "
                    "fecha_entrega=CASE WHEN %s='entregado' THEN NOW() "
                    "ELSE fecha_entrega END "
                    "WHERE id_envio=%s",
                    (target, target, shipment_id),
                )
            if target in ("entregado", "finalizada"):
                cur.execute(
                    "UPDATE renta SET estado=%s WHERE id_renta=%s AND zona=%s",
                    (
                        "en_curso" if target == "entregado" else "finalizada",
                        row["id_renta"],
                        row["zona"],
                    ),
                )
            return {"estado": target}
