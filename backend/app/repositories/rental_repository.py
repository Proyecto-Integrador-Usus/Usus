from datetime import datetime
from zoneinfo import ZoneInfo

from app.core.exceptions import ConflictError, NotFoundError
from app.db.postgres import PostgresDatabase
from app.schemas.models import RentalCreate, RentalOut, RentalStatusUpdate


class RentalRepository:
    """Repositorio transaccional de rentas (apoyado en triggers de no-sobreventa)."""

    def __init__(self, db: PostgresDatabase) -> None:
        self._db = db

    def create_rental(self, user_id: int, data: RentalCreate) -> RentalOut:
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT precio_dia, id_propietario
                FROM articulo
                WHERE id_articulo = %s AND zona = %s AND disponible
                  AND eliminado_en IS NULL FOR UPDATE
                """,
                (data.id_articulo, data.zona),
            )
            art = cur.fetchone()
            if art is None:
                raise NotFoundError(
                    f"Artículo {data.id_articulo} no encontrado en zona {data.zona}"
                )

            if data.fecha_inicio < datetime.now(ZoneInfo("America/Mexico_City")).date():
                raise ConflictError(
                    "Selecciona hoy o una fecha futura para iniciar la renta."
                )
            if art["id_propietario"] == user_id:
                raise ConflictError("No puedes rentar tu propio artículo.")

            cur.execute(
                """
                INSERT INTO renta (
                    id_usuario, id_articulo, zona, fecha_inicio, fecha_fin,
                    precio_dia_pactado, monto_total, estado
                )
                VALUES (%s, %s, %s, %s, %s, %s, 0, 'pendiente')
                RETURNING id_renta, id_usuario, id_articulo, zona, fecha_inicio,
                          fecha_fin, precio_dia_pactado, monto_total,
                          estado, fecha_registro
                """,
                (
                    user_id,
                    data.id_articulo,
                    data.zona,
                    data.fecha_inicio,
                    data.fecha_fin,
                    art["precio_dia"],
                ),
            )
            row = cur.fetchone()
            return RentalOut(**row)

    def list_by_user(self, user_id: int) -> list[RentalOut]:
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT id_renta, id_usuario, id_articulo, zona, fecha_inicio,
                       fecha_fin, precio_dia_pactado, monto_total,
                       estado, fecha_registro
                FROM renta
                WHERE id_usuario = %s
                ORDER BY fecha_registro DESC
                LIMIT 100
                """,
                (user_id,),
            )
            return [RentalOut(**row) for row in cur.fetchall()]

    def update_status(
        self, user, rental_id: int, zona: str, data: RentalStatusUpdate
    ) -> RentalOut:
        with self._db.transaction() as cur:
            cur.execute(
                """
                UPDATE renta r
                SET estado = %s
                WHERE id_renta = %s AND zona = %s
                  AND (%s = 'administrador' OR EXISTS (
                    SELECT 1 FROM articulo a WHERE a.id_articulo = r.id_articulo
                    AND a.zona = r.zona AND a.id_propietario = %s))
                RETURNING id_renta, id_usuario, id_articulo, zona, fecha_inicio,
                          fecha_fin, precio_dia_pactado, monto_total,
                          estado, fecha_registro
                """,
                (data.estado, rental_id, zona, user.role, user.user_id),
            )
            row = cur.fetchone()
            if row is None:
                raise NotFoundError(f"Renta {rental_id} no encontrada en zona {zona}")
            return RentalOut(**row)
