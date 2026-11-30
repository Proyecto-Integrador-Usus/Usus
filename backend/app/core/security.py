from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from typing import Callable

import jwt
from argon2 import PasswordHasher as Argon2Hasher
from argon2.exceptions import VerifyMismatchError
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import Settings, get_settings
from app.core.exceptions import ForbiddenError, UnauthorizedError

bearer_scheme = HTTPBearer(auto_error=False)


class PasswordService:
    """Gestiona hash y verificación de contraseñas con Argon2id."""

    def __init__(self) -> None:
        self._hasher = Argon2Hasher()

    def hash_password(self, plain_password: str) -> str:
        return self._hasher.hash(plain_password)

    def verify_password(self, plain_password: str, hashed_password: str) -> bool:
        try:
            return self._hasher.verify(hashed_password, plain_password)
        except VerifyMismatchError:
            return False


@dataclass(frozen=True)
class AuthenticatedUser:
    user_id: int
    email: str
    role: str
    zona: str


class TokenService:
    """Emite y valida tokens JWT con rol de usuario."""

    def __init__(self, settings: Settings) -> None:
        self._secret = settings.jwt_secret_key
        self._algorithm = settings.jwt_algorithm
        self._expire_minutes = settings.jwt_expire_minutes

    def create_access_token(self, user: AuthenticatedUser) -> str:
        now = datetime.now(UTC)
        payload = {
            "sub": str(user.user_id),
            "email": user.email,
            "role": user.role,
            "zona": user.zona,
            "iat": now,
            "exp": now + timedelta(minutes=self._expire_minutes),
        }
        return jwt.encode(payload, self._secret, algorithm=self._algorithm)

    def decode_token(self, token: str) -> AuthenticatedUser:
        try:
            payload = jwt.decode(token, self._secret, algorithms=[self._algorithm])
            return AuthenticatedUser(
                user_id=int(payload["sub"]),
                email=str(payload["email"]),
                role=str(payload["role"]),
                zona=str(payload["zona"]),
            )
        except (jwt.PyJWTError, KeyError, ValueError) as exc:
            raise UnauthorizedError("Token inválido o expirado") from exc


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    settings: Settings = Depends(get_settings),
) -> AuthenticatedUser:
    if credentials is None or not credentials.credentials:
        raise UnauthorizedError("Se requiere token de autenticación Bearer")
    return TokenService(settings).decode_token(credentials.credentials)


def require_roles(
    *allowed_roles: str,
) -> Callable[[AuthenticatedUser], AuthenticatedUser]:
    """Dependencia FastAPI para restringir acceso por rol."""

    def _checker(
        user: AuthenticatedUser = Depends(get_current_user),
    ) -> AuthenticatedUser:
        if user.role not in allowed_roles:
            raise ForbiddenError(f"Acceso denegado para el rol '{user.role}'")
        return user

    return _checker
