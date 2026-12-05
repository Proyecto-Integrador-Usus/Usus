from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, Field, field_validator

from app.api.deps import get_password_service, get_token_service, get_user_repo
from app.core.exceptions import UnauthorizedError
from app.core.security import (
    AuthenticatedUser,
    PasswordService,
    TokenService,
    get_current_user,
)
from app.repositories.user_repository import UserRepository
from app.schemas.models import LoginRequest, RegisterRequest, TokenResponse

router = APIRouter(prefix="/api/v1/auth", tags=["Autenticación"])


@router.post(
    "/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED
)
def register(
    payload: RegisterRequest,
    repo: UserRepository = Depends(get_user_repo),
    hasher: PasswordService = Depends(get_password_service),
    tokens: TokenService = Depends(get_token_service),
) -> TokenResponse:
    pw_hash = hasher.hash_password(payload.password)
    created = repo.create_user(payload, pw_hash)
    auth_user = AuthenticatedUser(
        user_id=created["user_id"],
        email=created["email"],
        role=created["role"],
        zona=created["zona"],
    )
    return TokenResponse(
        access_token=tokens.create_access_token(auth_user),
        role=auth_user.role,
        user_id=auth_user.user_id,
        zona=auth_user.zona,
    )


@router.post("/login", response_model=TokenResponse)
def login(
    payload: LoginRequest,
    repo: UserRepository = Depends(get_user_repo),
    hasher: PasswordService = Depends(get_password_service),
    tokens: TokenService = Depends(get_token_service),
) -> TokenResponse:
    user = repo.get_by_email(payload.correo)
    if user is None or not hasher.verify_password(
        payload.password, user["contrasena_hash"]
    ):
        raise UnauthorizedError("Correo o contraseña incorrectos")

    auth_user = AuthenticatedUser(
        user_id=user["id_usuario"],
        email=user["correo"],
        role=user["nombre_rol"],
        zona=user["zona"],
    )
    return TokenResponse(
        access_token=tokens.create_access_token(auth_user),
        direccion=user.get("direccion", ""),
        nombre=user.get("nombre", ""),
        apellido=user.get("apellido", ""),
        role=auth_user.role,
        user_id=auth_user.user_id,
        zona=auth_user.zona,
    )


@router.get("/me")
def me(current_user: AuthenticatedUser = Depends(get_current_user)) -> dict:
    return {
        "user_id": current_user.user_id,
        "email": current_user.email,
        "role": current_user.role,
        "zona": current_user.zona,
    }


class ProfileUpdateRequest(BaseModel):
    nombre: str = Field(min_length=2, max_length=80)
    apellido: str = Field(min_length=2, max_length=80)
    direccion: str = Field(min_length=8, max_length=200)

    @field_validator("nombre", "apellido")
    @classmethod
    def no_digits_in_name(cls, v: str) -> str:
        cleaned = v.strip()
        if len(cleaned) < 2 or any(ch.isdigit() for ch in cleaned):
            raise ValueError("Solo se permiten letras y espacios (mín. 2 caracteres).")
        return cleaned


@router.patch("/me")
def update_me(
    payload: ProfileUpdateRequest,
    current_user: AuthenticatedUser = Depends(get_current_user),
    repo: UserRepository = Depends(get_user_repo),
) -> dict:
    updated = repo.update_profile(
        current_user.user_id,
        payload.nombre,
        payload.apellido,
        payload.direccion,
    )
    return {**updated, "role": current_user.role, "zona": current_user.zona}


@router.get("/me/phone")
def my_phone(
    user: AuthenticatedUser = Depends(get_current_user),
    repo: UserRepository = Depends(get_user_repo),
) -> dict:
    return {"telefono": repo.own_phone(user.user_id)}
