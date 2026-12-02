from base64 import b64encode
from io import BytesIO
from unittest.mock import MagicMock

import httpx
import pytest
from PIL import Image

from app.api.deps import get_product_repo
from app.core.exceptions import UsusError
from app.core.security import AuthenticatedUser, get_current_user
from app.main import app
from app.repositories.product_repository import ProductRepository
from app.services.product_images import store_photo


@pytest.mark.anyio
async def test_publish_then_read_photo_from_another_client():
    image = BytesIO()
    Image.new("RGB", (7, 5), "purple").save(image, format="PNG")
    data = (
        "data:application/octet-stream;base64," + b64encode(image.getvalue()).decode()
    )
    db = MagicMock()
    cursor = db.transaction.return_value.__enter__.return_value
    repo = ProductRepository(db)
    cursor.fetchone.side_effect = [
        {"id_categoria": 1, "slug": "party"},
        {"id_articulo": 8},
    ]
    app.dependency_overrides[get_product_repo] = lambda: repo
    app.dependency_overrides[get_current_user] = lambda: AuthenticatedUser(
        1, "owner@example.org", "arrendador", "Centro"
    )
    transport = httpx.ASGITransport(app=app)
    remote_url = "https://example.org/silla.jpg"
    try:
        async with httpx.AsyncClient(
            transport=transport, base_url="http://linux"
        ) as client:
            created = await client.post(
                "/api/v1/products",
                json={
                    "name": "Silla",
                    "price_per_day": 100,
                    "location": "Centro",
                    "image_urls": [data, remote_url],
                },
            )
        assert created.status_code == 201
        ref = created.json()["image_url"]
        assert created.json()["image_urls"] == [ref, remote_url]
        digest, content = cursor.execute.call_args_list[1].args[1]
        assert ref == f"/api/v1/product-images/{digest}"
        assert cursor.execute.call_args_list[2].args[1][-3:-1] == (
            ref,
            [ref, remote_url],
        )
        cursor.fetchone.side_effect = [{"contenido": content}, None]
        async with httpx.AsyncClient(
            transport=transport, base_url="http://web"
        ) as reader:
            photo = await reader.get(ref)
            assert photo.status_code == 200
            assert photo.headers["content-type"] == "image/jpeg"
            assert Image.open(BytesIO(photo.content)).size == (7, 5)
            assert (await reader.get(ref)).status_code == 404
    finally:
        app.dependency_overrides.pop(get_product_repo)
        app.dependency_overrides.pop(get_current_user)


@pytest.mark.parametrize(
    "source",
    [
        "/home/user/foto.jpg",
        "blob:http://localhost/id",
        "data:application/octet-stream;base64,aGVsbG8=",
        "data:text/html;base64,AAAA",
    ],
)
def test_invalid_photo_is_not_saved(source):
    cursor = MagicMock()
    with pytest.raises(UsusError):
        store_photo(cursor, source)
    cursor.execute.assert_not_called()
