"""Firma Ed25519 sobre el digest SHA-256 de un archivo leído por bloques."""

import argparse
import hashlib
import os
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)


def digest(path: Path) -> bytes:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").digest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    keys = sub.add_parser("keygen")
    keys.add_argument("private", type=Path)
    keys.add_argument("public", type=Path)
    for action in ("sign", "verify"):
        p = sub.add_parser(action)
        p.add_argument("key", type=Path)
        p.add_argument("file", type=Path)
        p.add_argument("signature", type=Path)
    args = parser.parse_args()
    if args.action == "keygen":
        private = Ed25519PrivateKey.generate()
        with os.fdopen(
            os.open(args.private, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "wb"
        ) as stream:
            stream.write(private.private_bytes_raw())
        with args.public.open("xb") as stream:
            stream.write(private.public_key().public_bytes_raw())
    elif args.action == "sign":
        signing_key = Ed25519PrivateKey.from_private_bytes(args.key.read_bytes())
        args.signature.write_bytes(signing_key.sign(digest(args.file)))
    else:
        verifying_key = Ed25519PublicKey.from_public_bytes(args.key.read_bytes())
        try:
            verifying_key.verify(args.signature.read_bytes(), digest(args.file))
        except InvalidSignature:
            parser.exit(1, "Firma inválida.\n")
        print("Firma válida.")


if __name__ == "__main__":
    main()
