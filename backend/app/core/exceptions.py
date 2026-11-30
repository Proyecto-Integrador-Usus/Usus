from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse


class UsusError(Exception):
    """Excepción base de dominio para la plataforma USUS."""

    status_code: int = 400

    def __init__(self, message: str, status_code: int | None = None) -> None:
        super().__init__(message)
        self.message = message
        if status_code is not None:
            self.status_code = status_code


class NotFoundError(UsusError):
    status_code = 404


class ConflictError(UsusError):
    status_code = 409


class UnauthorizedError(UsusError):
    status_code = 401


class ForbiddenError(UsusError):
    status_code = 403


class DatabaseError(UsusError):
    status_code = 500


def register_exception_handlers(app: FastAPI) -> None:
    """Registra manejadores globales para convertir excepciones de dominio en JSON."""

    @app.exception_handler(UsusError)
    async def handle_usus_error(_request: Request, exc: UsusError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={"detail": exc.message},
        )
