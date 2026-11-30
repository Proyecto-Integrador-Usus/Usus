from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDatabase
from app.schemas.models import RegisterRequest


class UserRepository:
    """Acceso a datos para usuarios (usuario_publico + usuario_privado)."""

    def __init__(self, db: PostgresDatabase) -> None:
        self._db = db

    def create_user(self, data: RegisterRequest, password_hash: str) -> dict:
        with self._db.transaction() as cur:
            cur.execute("SELECT id_rol FROM rol WHERE nombre_rol = %s", (data.rol,))
            rol_row = cur.fetchone()
            if rol_row is None:
                raise NotFoundError(f"Rol no encontrado: {data.rol}")

            cur.execute(
                """
                INSERT INTO usuario_publico (id_rol, nombre, apellido, zona)
                VALUES (%s, %s, %s, %s)
                RETURNING id_usuario, zona
                """,
                (rol_row["id_rol"], data.nombre, data.apellido, data.zona),
            )
            pub = cur.fetchone()
            cur.execute(
                """
                INSERT INTO usuario_privado (
                    id_usuario, correo, telefono, direccion, contrasena_hash
                )
                VALUES (%s, %s, %s, %s, %s)
                """,
                (
                    pub["id_usuario"],
                    data.correo,
                    data.telefono,
                    data.direccion,
                    password_hash,
                ),
            )
            return {
                "user_id": pub["id_usuario"],
                "email": data.correo.strip().lower(),
                "role": data.rol,
                "zona": pub["zona"],
            }

    def get_by_email(self, email: str) -> dict | None:
        normalized = email.strip().lower()
        with self._db.transaction() as cur:
            cur.execute(
                """
                SELECT u.id_usuario, u.zona, u.correo, u.contrasena_hash, r.nombre_rol
                FROM usuario u
                JOIN rol r ON r.id_rol = u.id_rol
                WHERE u.correo = %s
                LIMIT 1
                """,
                (normalized,),
            )
            return cur.fetchone()
