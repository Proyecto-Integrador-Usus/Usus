import logging

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware

from app.api.health import router as health_router
from app.api.v1.admin import router as admin_router
from app.api.v1.analytics import router as analytics_router
from app.api.v1.auth import router as auth_router
from app.api.v1.operations import router as operations_router
from app.api.v1.products import photos_router
from app.api.v1.products import router as products_router
from app.api.v1.rentals import router as rentals_router
from app.core.config import get_settings
from app.core.exceptions import register_exception_handlers

settings = get_settings()
origins = [
    origin.strip() for origin in settings.cors_origins.split(",") if origin.strip()
]

app = FastAPI(title="Usus API", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins or ["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
register_exception_handlers(app)

app.include_router(health_router)
app.include_router(auth_router)
app.include_router(products_router)
app.include_router(photos_router)
app.include_router(rentals_router)
app.include_router(operations_router)
app.include_router(analytics_router)
app.include_router(admin_router)

# Solo la plantilla de ruta: nunca cabeceras, URL cruda, parámetros ni cuerpos.
access_log = logging.getLogger("uvicorn.error.usus.access")


@app.middleware("http")
async def log_access(request: Request, call_next):
    status_code = 500
    try:
        response = await call_next(request)
        status_code = response.status_code
        return response
    finally:
        route = getattr(request.scope.get("route"), "path", "<sin ruta>")
        event = "auth_denegada" if status_code in (401, 403) else "acceso"
        access_log.info(
            "%s metodo=%s ruta=%s estado=%d", event, request.method, route, status_code
        )
