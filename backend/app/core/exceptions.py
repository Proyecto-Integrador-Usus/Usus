from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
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

    @app.exception_handler(RequestValidationError)
    async def invalid_input(_request: Request, exc: RequestValidationError):
        labels = {
            "nombre": "Nombre",
            "apellido": "Apellido",
            "correo": "Correo",
            # Etiqueta del campo que se muestra en el formulario.
            "password": "Contraseña",  # nosec B105
            "name": "Artículo",
            "direccion": "Domicilio",
            "pickup_address": "Punto de recolección",
            "price_per_day": "Precio",
            "zona_entrega": "Zona de entrega",
        }
        hints = []
        for error in exc.errors():
            field = str(error["loc"][-1])
            label = labels.get(field, field.replace("_", " ").capitalize())
            ctx = error.get("ctx", {})
            if "min_length" in ctx:
                hint = f"escribe al menos {ctx['min_length']} caracteres"
            elif "max_length" in ctx:
                hint = f"usa hasta {ctx['max_length']} caracteres"
            elif error["type"] == "missing":
                hint = "completa este campo"
            elif "gt" in ctx:
                hint = f"introduce un valor mayor que {ctx['gt']}"
            elif error["type"] == "literal_error":
                hint = f"elige una opción válida ({ctx['expected']})"
            else:
                hint = str(ctx.get("error", "revisa el valor ingresado"))
            hints.append(f"{label}: {hint}.")
        return JSONResponse(status_code=422, content={"detail": " ".join(hints)})

    @app.exception_handler(UsusError)
    async def handle_usus_error(_request: Request, exc: UsusError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={"detail": exc.message},
        )
