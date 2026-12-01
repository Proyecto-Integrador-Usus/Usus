from fastapi import APIRouter, Depends, Path, Query, Response, status

from app.api.deps import get_product_repo
from app.core.security import AuthenticatedUser, get_current_user, require_roles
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


@router.get("/mine", response_model=list[ProductOut])
def my_products(
    current_user: AuthenticatedUser = Depends(get_current_user),
    repo: ProductRepository = Depends(get_product_repo),
) -> list[ProductOut]:
    return repo.list_products(owner_id=current_user.user_id, limit=None)


@router.post("", response_model=ProductOut, status_code=status.HTTP_201_CREATED)
def create_product(
    payload: ProductCreate,
    current_user: AuthenticatedUser = Depends(
        require_roles("arrendador", "administrador")
    ),
    repo: ProductRepository = Depends(get_product_repo),
) -> ProductOut:
    return repo.create_product(owner_id=current_user.user_id, data=payload)


@router.post("/{product_id}/edit", response_model=ProductOut)
def edit_product(
    product_id: int,
    payload: ProductCreate,
    current_user: AuthenticatedUser = Depends(
        require_roles("arrendador", "administrador")
    ),
    repo: ProductRepository = Depends(get_product_repo),
) -> ProductOut:
    return repo.save_product(current_user.user_id, payload, product_id=product_id)


@router.delete("/{product_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_product(
    product_id: int,
    current_user: AuthenticatedUser = Depends(get_current_user),
    repo: ProductRepository = Depends(get_product_repo),
) -> Response:
    repo.delete_product(current_user.user_id, product_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


photos_router = APIRouter(prefix="/api/v1/product-images", tags=["Catálogo"])


@photos_router.get("/{digest}", response_class=Response)
def product_photo(
    digest: str = Path(pattern=r"^[0-9a-f]{64}$"),
    repo: ProductRepository = Depends(get_product_repo),
) -> Response:
    return Response(
        repo.get_photo(digest),
        media_type="image/jpeg",
        headers={
            "Cache-Control": "public, max-age=31536000, immutable",
            "X-Content-Type-Options": "nosniff",
        },
    )
