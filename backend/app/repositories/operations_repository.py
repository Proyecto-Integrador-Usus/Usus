from app.db.postgres import PostgresDatabase
from app.schemas.models import PaymentCreate, ReportCreate, ReviewCreate, ShipmentCreate


class OperationsRepository:
    """Repositorio para pagos, envíos, reseñas y reportes."""

    def __init__(self, db: PostgresDatabase) -> None:
        self._db = db

    def create_payment(self, data: PaymentCreate) -> dict:
        with self._db.transaction() as cur:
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

    def create_shipment(self, data: ShipmentCreate) -> dict:
        with self._db.transaction() as cur:
            cur.execute(
                """
                INSERT INTO envio (id_renta, zona, tipo_envio, direccion, costo, estado)
                VALUES (%s, %s, %s, %s, %s, 'preparando')
                RETURNING id_envio, id_renta, zona, tipo_envio, direccion, costo, estado
                """,
                (data.id_renta, data.zona, data.tipo_envio, data.direccion, data.costo),
            )
            return dict(cur.fetchone())

    def create_review(self, data: ReviewCreate) -> dict:
        with self._db.transaction() as cur:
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
            cur.execute(
                """
                INSERT INTO reporte (id_usuario, id_renta, zona, tipo, descripcion)
                VALUES (%s, %s, %s, %s, %s)
                RETURNING id_reporte, id_usuario, id_renta, zona,
                          tipo, descripcion, fecha, estado
                """,
                (user_id, data.id_renta, data.zona, data.tipo, data.descripcion),
            )
            return dict(cur.fetchone())
