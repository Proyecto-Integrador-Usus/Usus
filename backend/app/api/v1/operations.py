from fastapi import APIRouter, Depends, status

from app.api.deps import get_operations_repo
from app.core.security import AuthenticatedUser, get_current_user, require_roles
from app.repositories.operations_repository import OperationsRepository
from app.schemas.models import PaymentCreate, ReportCreate, ReviewCreate, ShipmentCreate

router = APIRouter(prefix="/api/v1", tags=["Operaciones"])


@router.post("/payments", status_code=status.HTTP_201_CREATED)
def create_payment(
    payload: PaymentCreate,
    _user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_payment(payload)


@router.post("/shipments", status_code=status.HTTP_201_CREATED)
def create_shipment(
    payload: ShipmentCreate,
    _user: AuthenticatedUser = Depends(require_roles("arrendador", "administrador")),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_shipment(payload)


@router.post("/reviews", status_code=status.HTTP_201_CREATED)
def create_review(
    payload: ReviewCreate,
    _user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_review(payload)


@router.post("/reports", status_code=status.HTTP_201_CREATED)
def create_report(
    payload: ReportCreate,
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_report(user.user_id, payload)
