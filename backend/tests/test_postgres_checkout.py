"""Prueba real en PostgreSQL. El rollback final descarta los datos de negocio."""

import os
from contextlib import contextmanager
from decimal import Decimal
from uuid import uuid4

import httpx
import psycopg
import pytest
from psycopg.rows import dict_row

from app.api.deps import get_postgres_db
from app.core.config import get_settings
from app.main import app


@pytest.mark.anyio
@pytest.mark.skipif(os.getenv("USUS_TEST_POSTGRES") != "1", reason="requiere PG local")
async def test_checkout_lifecycle():
    with psycopg.connect(get_settings().database_url, row_factory=dict_row) as conn:
        with conn.transaction(force_rollback=True):

            class TestDb:
                @contextmanager
                def transaction(self):
                    with conn.transaction(), conn.cursor() as cur:
                        yield cur

            app.dependency_overrides[get_postgres_db] = TestDb
            try:
                async with httpx.AsyncClient(
                    transport=httpx.ASGITransport(app=app),
                    base_url="http://test/api/v1/",
                ) as client:
                    await lifecycle(client, conn)
            finally:
                app.dependency_overrides.pop(get_postgres_db)


async def lifecycle(client, conn):
    phone = "4491234567"
    signup = {
        "nombre": "Test",
        "apellido": "Usus",
        "telefono": phone,
        "rol": "arrendador",
        "password": uuid4().hex,
    }

    async def register():
        response = await client.post(
            "auth/register", json={**signup, "correo": f"{uuid4().hex}@example.test"}
        )
        assert response.status_code == 201, response.text
        return {"Authorization": "Bearer " + response.json()["access_token"]}

    invalid = await client.post(
        "auth/register", json={**signup, "correo": "incorrecto"}
    )
    assert invalid.status_code == 422
    assert "correo válido" in invalid.json()["detail"]
    owner, renter = await register(), await register()
    assert (await client.get("auth/me/phone", headers=renter)).json()[
        "telefono"
    ] == phone
    row = conn.execute(
        "SELECT telefono, telefono_cifrado FROM usuario_privado "
        "ORDER BY id_usuario DESC LIMIT 1"
    ).fetchone()
    assert (
        row["telefono"] == phone[-4:] and phone.encode() not in row["telefono_cifrado"]
    )
    product = (
        await client.post(
            "products",
            headers=owner,
            json={
                "name": "Artículo de prueba",
                "location": "Centro",
                "price_per_day": 25,
            },
        )
    ).json()
    line = {
        "id_articulo": int(product["id"]),
        "zona": product["zona"],
        "cantidad": 2,
        "fecha_inicio": "2030-02-01",
        "fecha_fin": "2030-02-02",
    }
    payload = {
        "solicitud": str(uuid4()),
        "items": [
            line,
            {
                **line,
                "cantidad": 1,
                "fecha_inicio": "2030-03-01",
                "fecha_fin": "2030-03-01",
            },
        ],
        "metodo_pago": "efectivo",
        "tipo_envio": "domicilio",
        "direccion": "Calle prueba 123",
        "total": 245,
    }
    own = await client.post("rentals/checkout", headers=owner, json=payload)
    assert own.status_code == 409 and "propio" in own.json()["detail"]
    own_direct = await client.post("rentals", headers=owner, json=line)
    assert own_direct.status_code == 409
    pickup = {**payload, "tipo_envio": "recoleccion_sucursal", "total": 125}
    refused = await client.post("rentals/checkout", headers=renter, json=pickup)
    assert refused.status_code == 409 and "domicilio" in refused.json()["detail"]
    wrong = await client.post(
        "rentals/checkout", headers=renter, json={**payload, "total": 100}
    )
    assert wrong.status_code == 409
    assert (await client.get("rentals/history", headers=renter)).json() == []
    result = await client.post("rentals/checkout", headers=renter, json=payload)
    assert result.status_code == 201, result.text
    retry = await client.post("rentals/checkout", headers=renter, json=payload)
    assert retry.json() == result.json()
    rental_id, second_id = result.json()["rentas"]
    key = {"id_renta": rental_id, "zona": product["zona"]}
    shipment, second_shipment = (await client.get("shipments", headers=renter)).json()
    assert (
        second_shipment["id_renta"] == second_id
        and Decimal(second_shipment["costo"]) == 0
    )
    path = f"shipments/{shipment['id_envio']}/status"
    assert (
        await client.post(path, headers=renter, json={"estado": "en_camino"})
    ).status_code == 404
    for actor, target in [
        (owner, "en_camino"),
        (renter, "entregado"),
        (owner, "finalizada"),
    ]:
        assert (
            await client.post(path, headers=actor, json={"estado": target})
        ).status_code == 200
    payment, second_payment = (await client.get("payments", headers=renter)).json()
    assert Decimal(second_payment["monto"]) == 25
    assert Decimal(payment["monto"]) == 220 and payment["estado"] == "pendiente"
    unauthorized = await client.post(
        "payments", headers=owner, json={**key, "monto": 1, "metodo_pago": "efectivo"}
    )
    assert unauthorized.status_code == 404
    status_path = f"rentals/{product['zona']}/{rental_id}/status"
    assert (
        await client.patch(status_path, headers=renter, json={"estado": "finalizada"})
    ).status_code == 404
    assert (
        await client.patch(status_path, headers=owner, json={"estado": "finalizada"})
    ).status_code == 200
    assert (
        await client.post(
            "reviews",
            headers=renter,
            json={**key, "calificacion": 5, "comentario": "Excelente"},
        )
    ).status_code == 201
    report = {
        **key,
        "tipo": "otro",
        "descripcion": "Ejemplo de reporte",
        "solicitud": str(uuid4()),
    }
    first = await client.post("reports", headers=renter, json=report)
    retry = await client.post("reports", headers=renter, json=report)
    assert first.status_code == retry.status_code == 201
    assert first.json()["id_reporte"] == retry.json()["id_reporte"]
    history = (await client.get("rentals/history", headers=renter)).json()
    reviewed = next(row for row in history if row["id_renta"] == rental_id)
    assert reviewed["review"]["calificacion"] == 5 and len(reviewed["reports"]) == 1

    point = "Av. de prueba 145, Centro"
    changed = await client.post(
        f"products/{product['id']}/edit",
        headers=owner,
        json={**product, "pickup_address": point},
    )
    assert changed.json()["pickup_address"] == point
    future = {**line, "fecha_inicio": "2030-04-10", "fecha_fin": "2030-04-10"}
    collected = await client.post(
        "rentals/checkout",
        headers=renter,
        json={
            **pickup,
            "items": [future],
            "total": 50,
            "solicitud": str(uuid4()),
            "direccion": "Dirección del cliente",
            "zona_entrega": "Sur",
        },
    )
    assert collected.status_code == 201, collected.text
    shipments = (await client.get("shipments", headers=renter)).json()
    last = next(s for s in shipments if s["id_renta"] == collected.json()["rentas"][0])
    assert last["direccion"] == point and last["zona_entrega"] == product["zona"]
