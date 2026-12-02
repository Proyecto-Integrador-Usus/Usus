import hashlib
from datetime import datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from app.core.exceptions import ConflictError, NotFoundError
from app.db.postgres import PostgresDatabase
from app.schemas.models import CheckoutRequest


def checkout(db: PostgresDatabase, user_id: int, data: CheckoutRequest) -> list[int]:
    fingerprint = hashlib.sha256(data.model_dump_json().encode()).hexdigest()
    with db.transaction() as cur:
        cur.execute(
            "INSERT INTO checkout(id_usuario, solicitud, huella) VALUES (%s,%s,%s) "
            "ON CONFLICT DO NOTHING",
            (user_id, data.solicitud, fingerprint),
        )
        cur.execute(
            "SELECT huella, rentas FROM checkout WHERE id_usuario=%s "
            "AND solicitud=%s FOR UPDATE",
            (user_id, data.solicitud),
        )
        previous = cur.fetchone()
        if previous["huella"] != fingerprint:
            raise ConflictError("El folio corresponde a otro pedido")
        if previous["rentas"]:
            return previous["rentas"]

        # Orden estable de bloqueos para carritos con artículos compartidos.
        cur.execute(
            "SELECT id_articulo, zona, precio_dia, deposito, id_propietario, "
            "punto_recoleccion FROM articulo "
            "WHERE id_articulo=ANY(%s) AND disponible AND eliminado_en IS NULL "
            "ORDER BY id_articulo, zona FOR UPDATE",
            ([item.id_articulo for item in data.items],),
        )
        products = {(r["id_articulo"], r["zona"]): r for r in cur.fetchall()}
        ids = []
        total = Decimal(0)
        for item in data.items:
            product = products.get((item.id_articulo, item.zona))
            if not product:
                raise NotFoundError("El artículo ya no está disponible")
            if product["id_propietario"] == user_id:
                raise ConflictError("No puedes rentar tu propio artículo.")
            pickup = data.tipo_envio == "recoleccion_sucursal"
            if pickup and not product["punto_recoleccion"]:
                raise ConflictError("Este artículo solo admite envío a domicilio.")
            if item.fecha_inicio < datetime.now(ZoneInfo("America/Mexico_City")).date():
                raise ConflictError(
                    "Selecciona hoy o una fecha futura para iniciar la renta."
                )
            days = (item.fecha_fin - item.fecha_inicio).days + 1
            if days <= 0:
                raise ConflictError("Periodo de renta inválido")
            freight = 120 if not ids and data.tipo_envio == "domicilio" else 0
            amount = product["precio_dia"] * days * item.cantidad + freight
            cur.execute(
                "INSERT INTO renta(id_usuario,id_articulo,zona,fecha_inicio,fecha_fin,"
                "precio_dia_pactado,cantidad,deposito_pactado,monto_total,estado) "
                "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,'confirmada') RETURNING id_renta",
                (
                    user_id,
                    item.id_articulo,
                    item.zona,
                    item.fecha_inicio,
                    item.fecha_fin,
                    product["precio_dia"],
                    item.cantidad,
                    product["deposito"] * item.cantidad,
                    amount,
                ),
            )
            rental_id = cur.fetchone()["id_renta"]
            cur.execute(
                "INSERT INTO pago(id_renta,zona,monto,metodo_pago,estado) "
                "VALUES (%s,%s,%s,%s,%s)",
                (
                    rental_id,
                    item.zona,
                    amount,
                    data.metodo_pago,
                    "pendiente"
                    if data.metodo_pago in ("efectivo", "oxxo")
                    else "completado",
                ),
            )
            cur.execute(
                "INSERT INTO envio(id_renta,zona,tipo_envio,direccion,costo,"
                "instrucciones,zona_entrega) VALUES (%s,%s,%s,%s,%s,%s,%s)",
                (
                    rental_id,
                    item.zona,
                    data.tipo_envio,
                    product["punto_recoleccion"] if pickup else data.direccion,
                    freight,
                    data.instrucciones,
                    item.zona if pickup else data.zona_entrega,
                ),
            )
            ids.append(rental_id)
            total += amount
        if total != data.total:
            raise ConflictError("Cambió el precio. Actualiza el carrito.")
        cur.execute(
            "UPDATE checkout SET rentas=%s WHERE id_usuario=%s AND solicitud=%s",
            (ids, user_id, data.solicitud),
        )
        return ids
