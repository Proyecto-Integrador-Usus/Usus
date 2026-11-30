from datetime import date

import httpx
import pytest

from app.api.deps import (
    get_operations_repo,
    get_product_repo,
    get_rental_repo,
    get_user_repo,
)
from app.core.config import Settings, get_settings
from app.core.exceptions import ConflictError
from app.core.security import AuthenticatedUser, PasswordService, TokenService
from app.main import app
from app.schemas.models import ProductOut, RentalOut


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
        self, category=None, zona=None, search=None, limit=50
    ) -> list[ProductOut]:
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

    def update_status(self, rental_id: int, zona: str, data) -> RentalOut:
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
    def create_payment(self, data) -> dict:
        return {"id_pago": 1, "monto": data.monto, "estado": "completado"}

    def create_shipment(self, data) -> dict:
        return {"id_envio": 1, "tipo_envio": data.tipo_envio, "estado": "preparando"}

    def create_review(self, data) -> dict:
        return {"id_resena": 1, "calificacion": data.calificacion}

    def create_report(self, user_id: int, data) -> dict:
        return {"id_reporte": 1, "id_usuario": user_id, "estado": "abierto"}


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
