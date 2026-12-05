"""Crea o promueve la cuenta de administrador de USUS."""

from __future__ import annotations

import argparse

import psycopg

from app.core.config import get_settings
from app.core.security import PasswordService
from app.services.phone_crypto import phone_cipher


def ensure_admin(email: str, password: str, nombre: str, apellido: str) -> None:
    settings = get_settings()
    pw_hash = PasswordService().hash_password(password)
    phone_enc = (
        phone_cipher().encrypt(b"4490000000").decode("ascii")
        if settings.phone_encryption_key
        else "4490000000"
    )

    with psycopg.connect(settings.database_url, autocommit=True) as conn:
        role_row = conn.execute(
            "SELECT id_rol FROM rol WHERE nombre_rol = 'administrador'"
        ).fetchone()
        if role_row is None:
            role_row = conn.execute(
                "INSERT INTO rol (nombre_rol, descripcion) "
                "VALUES ('administrador', 'Administrador global') RETURNING id_rol"
            ).fetchone()
        admin_rol_id = role_row[0]

        existing = conn.execute(
            "SELECT id_usuario FROM usuario_privado WHERE correo = %s",
            (email,),
        ).fetchone()
        if existing:
            uid = existing[0]
            conn.execute(
                "UPDATE usuario_privado SET contrasena_hash = %s WHERE id_usuario = %s",
                (pw_hash, uid),
            )
            conn.execute(
                "UPDATE usuario_publico SET id_rol = %s WHERE id_usuario = %s",
                (admin_rol_id, uid),
            )
            print(f"Usuario {email} actualizado a administrador (id={uid}).")
        else:
            uid = conn.execute(
                """
                INSERT INTO usuario_publico (id_rol, nombre, apellido, zona)
                VALUES (%s, %s, %s, 'Centro')
                RETURNING id_usuario
                """,
                (admin_rol_id, nombre, apellido),
            ).fetchone()[0]
            conn.execute(
                """
                INSERT INTO usuario_privado
                    (id_usuario, correo, telefono, contrasena_hash,
                     telefono_cifrado, direccion)
                VALUES (%s, %s, %s, %s, %s, %s)
                """,
                (
                    uid,
                    email,
                    "4490000000",
                    pw_hash,
                    phone_enc.encode("ascii"),
                    "Centro Operativo Usus, Aguascalientes",
                ),
            )
            print(f"Administrador creado: {email} (id={uid}).")


def main() -> None:
    parser = argparse.ArgumentParser(description="Crea o promueve un administrador.")
    parser.add_argument("--email", default="admin@usus.mx")
    parser.add_argument("--password", default="AdminUsus2026!")
    parser.add_argument("--nombre", default="Admin")
    parser.add_argument("--apellido", default="Usus")
    args = parser.parse_args()
    ensure_admin(args.email, args.password, args.nombre, args.apellido)


if __name__ == "__main__":
    main()
