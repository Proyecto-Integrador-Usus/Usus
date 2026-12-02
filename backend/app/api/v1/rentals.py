from fastapi import APIRouter, Depends, status

from app.api.deps import get_postgres_db, get_rental_repo
from app.core.security import AuthenticatedUser, get_current_user, require_roles
from app.db.postgres import PostgresDatabase
from app.repositories.checkout import checkout
from app.repositories.rental_repository import RentalRepository
from app.schemas.models import (
    CheckoutRequest,
    RentalCreate,
    RentalOut,
    RentalStatusUpdate,
    ZonaType,
)

router = APIRouter(prefix="/api/v1/rentals", tags=["Rentas"])


@router.get("", response_model=list[RentalOut])
def my_rentals(
    current_user: AuthenticatedUser = Depends(get_current_user),
    repo: RentalRepository = Depends(get_rental_repo),
) -> list[RentalOut]:
    return repo.list_by_user(current_user.user_id)


@router.post("", response_model=RentalOut, status_code=status.HTTP_201_CREATED)
def create_rental(
    payload: RentalCreate,
    current_user: AuthenticatedUser = Depends(
        require_roles("arrendatario", "arrendador", "administrador")
    ),
    repo: RentalRepository = Depends(get_rental_repo),
) -> RentalOut:
    return repo.create_rental(current_user.user_id, payload)


@router.patch("/{zona}/{rental_id}/status", response_model=RentalOut)
def update_rental_status(
    zona: ZonaType,
    rental_id: int,
    payload: RentalStatusUpdate,
    _current_user: AuthenticatedUser = Depends(
        require_roles("arrendador", "administrador")
    ),
    repo: RentalRepository = Depends(get_rental_repo),
) -> RentalOut:
    return repo.update_status(
        _current_user, rental_id=rental_id, zona=zona, data=payload
    )


@router.post("/checkout", status_code=201)
def confirm_checkout(
    data: CheckoutRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    db: PostgresDatabase = Depends(get_postgres_db),
) -> dict:
    return {"rentas": checkout(db, user.user_id, data)}


@router.get("/history")
def history(
    user: AuthenticatedUser = Depends(get_current_user),
    db: PostgresDatabase = Depends(get_postgres_db),
) -> list[dict]:
    with db.transaction() as cur:
        cur.execute(
            """
            SELECT r.*, a.nombre, c.slug AS category, a.ubicacion, a.image_url,
              e.id_envio, e.tipo_envio, e.estado AS envio_estado,
              e.fecha_envio, e.fecha_entrega, e.fecha_inicio_devolucion,
              e.guia_devolucion, e.fecha_devolucion_recibida,
              (SELECT to_jsonb(s) FROM resena s WHERE s.id_renta=r.id_renta
               AND s.zona=r.zona) AS review,
              ARRAY(SELECT to_jsonb(t) FROM reporte t WHERE t.id_renta=r.id_renta
               AND t.zona=r.zona ORDER BY t.fecha DESC) AS reports
            FROM renta r JOIN articulo a USING(id_articulo,zona)
            JOIN categoria c USING(id_categoria)
            LEFT JOIN envio e ON e.id_renta=r.id_renta AND e.zona=r.zona
            WHERE r.id_usuario=%s ORDER BY r.fecha_registro DESC, r.id_renta
            """,
            (user.user_id,),
        )
        return cur.fetchall()


@router.get("/owner")
def owner_rentals(
    user: AuthenticatedUser = Depends(
        require_roles("arrendador", "administrador")
    ),
    db: PostgresDatabase = Depends(get_postgres_db),
) -> list[dict]:
    with db.transaction() as cur:
        cur.execute(
            """
            SELECT r.id_renta, r.zona, r.id_articulo, a.nombre AS articulo_nombre,
                   r.cantidad, r.fecha_inicio, r.fecha_fin, r.monto_total,
                   r.estado AS renta_estado, r.fecha_registro,
                   CONCAT('USUS-', UPPER(LEFT(r.zona, 1)), '-', r.id_renta) AS folio,
                   CONCAT(cli.nombre, ' ', cli.apellido) AS cliente_nombre,
                   e.id_envio, e.tipo_envio, e.direccion,
                   e.estado AS envio_estado, e.fecha_envio, e.fecha_entrega,
                   e.fecha_inicio_devolucion, e.guia_devolucion,
                   e.fecha_devolucion_recibida
            FROM renta r
            JOIN articulo a ON a.id_articulo = r.id_articulo AND a.zona = r.zona
            JOIN usuario_publico cli ON cli.id_usuario = r.id_usuario
            LEFT JOIN envio e ON e.id_renta = r.id_renta AND e.zona = r.zona
            WHERE a.id_propietario = %s
            ORDER BY r.fecha_registro DESC, r.id_renta DESC
            LIMIT 100
            """,
            (user.user_id,),
        )
        return cur.fetchall()
