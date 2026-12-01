"""Cifrado Fernet de teléfonos y migración reanudable de registros anteriores."""

import argparse
import os
from pathlib import Path

from cryptography.fernet import Fernet

from app.core.config import get_settings
from app.core.exceptions import DatabaseError
from app.db.postgres import PostgresDatabase


def phone_cipher() -> Fernet:
    key = get_settings().phone_encryption_key
    if not key:
        raise DatabaseError("Falta configurar la clave de cifrado de teléfonos.")
    return Fernet(key.get_secret_value())


def migrate() -> int:
    cipher = phone_cipher()
    db = PostgresDatabase(get_settings().database_url)
    count = 0
    while True:
        with db.transaction() as cur:
            cur.execute(
                "SELECT id_usuario, telefono FROM usuario_privado "
                "WHERE telefono_cifrado IS NULL ORDER BY id_usuario "
                "LIMIT 500 FOR UPDATE"
            )
            rows = cur.fetchall()
            if not rows:
                return count
            for row in rows:
                phone = row["telefono"].strip()
                cur.execute(
                    "UPDATE usuario_privado SET telefono=%s, telefono_cifrado=%s "
                    "WHERE id_usuario=%s",
                    (phone[-4:], cipher.encrypt(phone.encode()), row["id_usuario"]),
                )
            count += len(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["init", "migrate"])
    action = parser.parse_args().action
    if action == "migrate":
        print(f"Teléfonos migrados: {migrate()}")
        return
    if get_settings().phone_encryption_key:
        print("La clave ya está configurada.")
        return
    path = Path(".env")
    path.touch(mode=0o600, exist_ok=True)
    os.chmod(path, 0o600)
    with path.open("a", encoding="utf-8") as env:
        env.write("\nPHONE_ENCRYPTION_KEY=" + Fernet.generate_key().decode() + "\n")


if __name__ == "__main__":
    main()
