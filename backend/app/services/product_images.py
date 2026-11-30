import base64
import binascii
import hashlib
from io import BytesIO
from urllib.parse import urlsplit

from PIL import Image, ImageOps
from psycopg import Cursor

from app.core.exceptions import UsusError

MAX_BYTES = 3 * 1024 * 1024
IMAGE_PATH = "/api/v1/product-images/"


def store_photo(cur: Cursor, source: str) -> str:
    """Return a portable gallery reference inside the product transaction."""
    if not source.startswith("data:"):
        if len(source) <= 4096:
            if source.startswith("assets/") and ".." not in source.split("/"):
                return source
            try:
                url = urlsplit(source)
                if (
                    url.scheme in {"http", "https"}
                    and url.hostname
                    and not url.username
                ):
                    return source
            except ValueError:
                pass
        raise UsusError("La foto debe ser un archivo o una URL HTTP válida.", 422)

    header, _, encoded = source.partition(",")
    if (
        header != "data:application/octet-stream;base64"
        or len(encoded) > MAX_BYTES * 4 // 3
    ):
        raise UsusError("Envía una foto de hasta 3 MiB.", 422)
    try:
        raw = base64.b64decode(encoded, validate=True)
        with Image.open(BytesIO(raw), formats=["JPEG", "PNG", "WEBP"]) as photo:
            if photo.width * photo.height > 16_000_000:
                raise UsusError("La foto supera los 16 megapíxeles.", 422)
            photo.thumbnail((1600, 1600))
            rgb = ImageOps.exif_transpose(photo).convert("RGB")
            rgb.info.clear()
            output = BytesIO()
            rgb.save(output, format="JPEG", quality=85)
    except (
        ValueError,
        OSError,
        SyntaxError,
        binascii.Error,
        Image.DecompressionBombError,
    ):
        raise UsusError("Selecciona una imagen JPEG, PNG o WebP válida.", 422) from None

    content = output.getvalue()
    digest = hashlib.sha256(content).hexdigest()
    cur.execute(
        "INSERT INTO articulo_imagen (hash_sha256, contenido) VALUES (%s, %s) "
        "ON CONFLICT (hash_sha256) DO NOTHING",
        (digest, content),
    )
    return IMAGE_PATH + digest
