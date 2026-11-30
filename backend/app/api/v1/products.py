from fastapi import APIRouter, Depends, Query, status

from app.api.deps import get_product_repo
from app.core.security import AuthenticatedUser, require_roles
from app.repositories.product_repository import ProductRepository
from app.schemas.models import ProductCreate, ProductOut, ZonaType

router = APIRouter(prefix="/api/v1/products", tags=["Catálogo"])


@router.get("", response_model=list[ProductOut])
def list_products(
    category: str | None = Query(default=None),
    zona: ZonaType | None = Query(default=None),
    search: str | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    repo: ProductRepository = Depends(get_product_repo),
) -> list[ProductOut]:
    return repo.list_products(category=category, zona=zona, search=search, limit=limit)


@router.post("", response_model=ProductOut, status_code=status.HTTP_201_CREATED)
def create_product(
    payload: ProductCreate,
    current_user: AuthenticatedUser = Depends(
        require_roles("arrendador", "administrador")
    ),
    repo: ProductRepository = Depends(get_product_repo),
) -> ProductOut:
    return repo.create_product(owner_id=current_user.user_id, data=payload)
