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
              (SELECT to_jsonb(s) FROM resena s WHERE s.id_renta=r.id_renta
               AND s.zona=r.zona) AS review,
              ARRAY(SELECT to_jsonb(t) FROM reporte t WHERE t.id_renta=r.id_renta
               AND t.zona=r.zona ORDER BY t.fecha DESC) AS reports
            FROM renta r JOIN articulo a USING(id_articulo,zona)
            JOIN categoria c USING(id_categoria)
            WHERE r.id_usuario=%s ORDER BY r.fecha_registro DESC, r.id_renta
            """,
            (user.user_id,),
        )
        return cur.fetchall()
