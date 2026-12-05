from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDatabase
from app.schemas.models import RegisterRequest
from app.services.phone_crypto import phone_cipher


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
                    id_usuario, correo, telefono, direccion, contrasena_hash,
                    telefono_cifrado
                )
                VALUES (%s, %s, %s, %s, %s, %s)
                """,
                (
                    pub["id_usuario"],
                    data.correo,
                    data.telefono.strip()[-4:],
                    data.direccion,
                    password_hash,
                    phone_cipher().encrypt(data.telefono.strip().encode()),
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
                SELECT u.id_usuario, u.zona, u.correo, u.contrasena_hash, r.nombre_rol,
                       u.direccion, u.nombre, u.apellido
                FROM usuario u
                JOIN rol r ON r.id_rol = u.id_rol
                WHERE u.correo = %s
                LIMIT 1
                """,
                (normalized,),
            )
            return cur.fetchone()

    def own_phone(self, user_id: int) -> str:
        with self._db.transaction() as cur:
            cur.execute(
                "SELECT telefono, telefono_cifrado FROM usuario_privado "
                "WHERE id_usuario=%s",
                (user_id,),
            )
            row = cur.fetchone()
        if not row:
            raise NotFoundError("Usuario desconocido")
        if row["telefono_cifrado"] is None:
            return row["telefono"]
        return phone_cipher().decrypt(bytes(row["telefono_cifrado"])).decode()

    def update_profile(
        self, user_id: int, nombre: str, apellido: str, direccion: str
    ) -> dict:
        with self._db.transaction() as cur:
            cur.execute(
                """
                UPDATE usuario_publico
                SET nombre = %s, apellido = %s
                WHERE id_usuario = %s
                """,
                (nombre.strip(), apellido.strip(), user_id),
            )
            cur.execute(
                """
                UPDATE usuario_privado
                SET direccion = %s
                WHERE id_usuario = %s
                RETURNING id_usuario, correo, direccion
                """,
                (direccion.strip(), user_id),
            )
            priv = cur.fetchone()
            if priv is None:
                raise NotFoundError("Usuario no encontrado")
            return {
                "user_id": priv["id_usuario"],
                "email": priv["correo"],
                "nombre": nombre.strip(),
                "apellido": apellido.strip(),
                "direccion": priv["direccion"],
            }
