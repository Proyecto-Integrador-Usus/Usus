from datetime import date
from unittest.mock import MagicMock

import httpx
import pytest

from app.api.deps import (
    get_operations_repo,
    get_product_repo,
    get_rental_repo,
    get_user_repo,
)
from app.core.config import Settings, get_settings
from app.core.exceptions import ConflictError, NotFoundError
from app.core.security import AuthenticatedUser, PasswordService, TokenService
from app.main import app
from app.repositories.product_repository import ProductRepository
from app.schemas.models import ProductCreate, ProductOut, RentalOut


class FakeUserRepo:
    def __init__(self) -> None:
        self._hasher = PasswordService()

    def create_user(self, data, password_hash: str) -> dict:
        return {
            "user_id": 10,
            "email": data.correo.lower(),
            "role": data.rol,
            "zona": data.zona,
        }

    def get_by_email(self, email: str) -> dict | None:
        if email.lower() == "juan@usus.mx":
            return {
                "id_usuario": 1,
                "zona": "Centro",
                "correo": "juan@usus.mx",
                "contrasena_hash": self._hasher.hash_password("Secreta123!"),
                "nombre_rol": "arrendador",
            }
        return None


class FakeProductRepo:
    def list_products(
        self, category=None, zona=None, search=None, limit=50, owner_id=None
    ) -> list[ProductOut]:
        if owner_id is not None and owner_id != 1:
            return []
        return [
            ProductOut(
                id="1",
                name="Paquete 10 Sillas + Tablón",
                category="party",
                price_per_day=250.0,
                location="Zona Centro, Aguascalientes",
                zona="Centro",
                rating=4.9,
            )
        ]

    def create_product(self, owner_id: int, data) -> ProductOut:
        return ProductOut(
            id="99",
            name=data.name,
            category=data.category,
            price_per_day=data.price_per_day,
            location=data.location,
            zona=data.zona,
        )


class FakeRentalRepo:
    def create_rental(self, user_id: int, data) -> RentalOut:
        if data.id_articulo == 999:
            raise ConflictError("El artículo 999 no está disponible")
        return RentalOut(
            id_renta=50,
            id_usuario=user_id,
            id_articulo=data.id_articulo,
            zona=data.zona,
            fecha_inicio=data.fecha_inicio,
            fecha_fin=data.fecha_fin,
            precio_dia_pactado=250.0,
            monto_total=500.0,
            estado="pendiente",
        )

    def list_by_user(self, user_id: int) -> list[RentalOut]:
        return []

    def update_status(self, user, rental_id: int, zona: str, data) -> RentalOut:
        return RentalOut(
            id_renta=rental_id,
            id_usuario=1,
            id_articulo=1,
            zona=zona,
            fecha_inicio=date(2026, 12, 1),
            fecha_fin=date(2026, 12, 2),
            precio_dia_pactado=250.0,
            monto_total=500.0,
            estado=data.estado,
        )


class FakeOpsRepo:
    def create_payment(self, user_id, data) -> dict:
        return {"id_pago": 1, "monto": data.monto, "estado": "completado"}

    def create_shipment(self, user, data) -> dict:
        return {"id_envio": 1, "tipo_envio": data.tipo_envio, "estado": "preparando"}

    def create_review(self, user_id, data) -> dict:
        return {"id_resena": 1, "calificacion": data.calificacion}

    def create_report(self, user_id: int, data) -> dict:
        return {"id_reporte": 1, "id_usuario": user_id, "estado": "abierto"}

    def advance_shipment(
        self, shipment_id: int, user, target: str, guia_devolucion: str = ""
    ) -> dict:
        return {
            "estado": target,
            "envio_estado": target,
            "guia_devolucion": guia_devolucion,
        }


@pytest.fixture
def override_deps():
    test_settings = Settings(jwt_secret_key="test-secret-key-with-at-least-32-bytes")
    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_user_repo] = FakeUserRepo
    app.dependency_overrides[get_product_repo] = FakeProductRepo
    app.dependency_overrides[get_rental_repo] = FakeRentalRepo
    app.dependency_overrides[get_operations_repo] = FakeOpsRepo
    yield test_settings
    app.dependency_overrides.clear()


@pytest.mark.anyio
async def test_auth_login_and_me(override_deps) -> None:
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        res = await client.post(
            "/api/v1/auth/login",
            json={"correo": "juan@usus.mx", "password": "Secreta123!"},
        )
        assert res.status_code == 200
        token = res.json()["access_token"]

        me_res = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert me_res.status_code == 200
        assert me_res.json()["role"] == "arrendador"


@pytest.mark.anyio
async def test_products_and_role_protection(override_deps) -> None:
    token_svc = TokenService(override_deps)
    arrendatario_token = token_svc.create_access_token(
        AuthenticatedUser(
            user_id=2, email="c@usus.mx", role="arrendatario", zona="Norte"
        )
    )
    arrendador_token = token_svc.create_access_token(
        AuthenticatedUser(
            user_id=1, email="a@usus.mx", role="arrendador", zona="Centro"
        )
    )

    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        list_res = await client.get("/api/v1/products")
        assert list_res.status_code == 200
        assert len(list_res.json()) == 1

        forbidden = await client.post(
            "/api/v1/products",
            headers={"Authorization": f"Bearer {arrendatario_token}"},
            json={"name": "Silla", "price_per_day": 20, "location": "Centro"},
        )
        assert forbidden.status_code == 403

        created = await client.post(
            "/api/v1/products",
            headers={"Authorization": f"Bearer {arrendador_token}"},
            json={"name": "Silla", "price_per_day": 20, "location": "Centro"},
        )
        assert created.status_code == 201
        assert created.json()["id"] == "99"


def test_product_query_filters_owner_before_limit() -> None:
    db = MagicMock()
    cursor = db.transaction.return_value.__enter__.return_value
    ProductRepository(db).list_products(owner_id=23, limit=None)
    query, params = cursor.execute.call_args.args
    assert "WHERE 1=1 AND a.id_propietario = %s" in query
    assert params == (23, None)


@pytest.mark.anyio
async def test_my_products_are_scoped_to_authenticated_owner(override_deps) -> None:
    tokens = TokenService(override_deps)
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        path = "/api/v1/products/mine"
        assert (await client.get(path)).status_code == 401
        for owner, expected in [(1, ["1"]), (2, [])]:
            token = tokens.create_access_token(
                AuthenticatedUser(owner, f"{owner}@example.org", "arrendador", "Sur")
            )
            response = await client.get(
                path,
                params={"owner_id": 1},
                headers={"Authorization": f"Bearer {token}"},
            )
            assert response.status_code == 200
            assert [product["id"] for product in response.json()] == expected


@pytest.mark.anyio
async def test_rentals_and_conflict_handler(override_deps) -> None:
    token_svc = TokenService(override_deps)
    token = token_svc.create_access_token(
        AuthenticatedUser(
            user_id=3, email="cli@usus.mx", role="arrendatario", zona="Sur"
        )
    )
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        ok = await client.post(
            "/api/v1/rentals",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "id_articulo": 1,
                "zona": "Centro",
                "fecha_inicio": "2026-12-01",
                "fecha_fin": "2026-12-02",
            },
        )
        assert ok.status_code == 201

        conflict = await client.post(
            "/api/v1/rentals",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "id_articulo": 999,
                "zona": "Centro",
                "fecha_inicio": "2026-12-01",
                "fecha_fin": "2026-12-02",
            },
        )
        assert conflict.status_code == 409


@pytest.mark.anyio
async def test_shipment_return_flow_states(override_deps) -> None:
    token_svc = TokenService(override_deps)
    token = token_svc.create_access_token(
        AuthenticatedUser(
            user_id=1, email="juan@usus.mx", role="arrendador", zona="Centro"
        )
    )
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        ret = await client.post(
            "/api/v1/shipments/10/status",
            headers={"Authorization": f"Bearer {token}"},
            json={"estado": "devolucion_en_camino", "guia_devolucion": "GUIA-123"},
        )
        assert ret.status_code == 200
        assert ret.json()["estado"] == "devolucion_en_camino"

        done = await client.post(
            "/api/v1/shipments/10/status",
            headers={"Authorization": f"Bearer {token}"},
            json={"estado": "devolucion_recibida"},
        )
        assert done.status_code == 200
        assert done.json()["estado"] == "devolucion_recibida"


def test_edit_requires_owned_product_before_saving_images():
    db = MagicMock()
    cursor = db.transaction.return_value.__enter__.return_value
    cursor.fetchone.return_value = None
    payload = ProductCreate(name="Escalera", price_per_day=200, location="Centro")
    with pytest.raises(NotFoundError):
        ProductRepository(db).save_product(2, payload, product_id=17)
    query, params = cursor.execute.call_args.args
    assert cursor.execute.call_count == 1
    assert "id_articulo = %s AND id_propietario = %s" in query
    assert "eliminado_en IS NULL FOR UPDATE" in query
    assert params == (17, 2)
