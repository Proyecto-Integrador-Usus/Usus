from fastapi import APIRouter, Depends, status

from app.api.deps import get_rental_repo
from app.core.security import AuthenticatedUser, get_current_user, require_roles
from app.repositories.rental_repository import RentalRepository
from app.schemas.models import RentalCreate, RentalOut, RentalStatusUpdate, ZonaType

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
    return repo.update_status(rental_id=rental_id, zona=zona, data=payload)
