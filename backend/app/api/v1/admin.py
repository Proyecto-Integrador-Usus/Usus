from pathlib import Path
from typing import Literal

from fastapi import APIRouter, Depends
from fastapi.responses import FileResponse
from pydantic import BaseModel

from app.api.deps import get_mongo_db, get_postgres_db
from app.core.config import Settings, get_settings
from app.core.exceptions import NotFoundError
from app.core.security import AuthenticatedUser, require_roles
from app.db.mongo import MongoDatabase
from app.db.postgres import PostgresDatabase
from app.services.admin_service import AdminService
from app.services.analytics_service import AnalyticsService

router = APIRouter(prefix="/api/v1/admin", tags=["Administración"])

ALLOWED_EXPORTS = {
    "resumen_analitica.json": "application/json",
    "ingresos_por_zona.csv": "text/csv; charset=utf-8",
}


def get_admin_service(
    pg_db: PostgresDatabase = Depends(get_postgres_db),
    mongo_db: MongoDatabase = Depends(get_mongo_db),
) -> AdminService:
    return AdminService(pg_db=pg_db, mongo_db=mongo_db)


class ReportStatusPayload(BaseModel):
    estado: Literal["abierto", "en_revision", "resuelto"]


@router.get("/overview")
def admin_overview(
    _admin: AuthenticatedUser = Depends(require_roles("administrador")),
    service: AdminService = Depends(get_admin_service),
) -> dict:
    return service.get_overview()


@router.patch("/reports/{report_id}")
def update_report_status(
    report_id: int,
    payload: ReportStatusPayload,
    _admin: AuthenticatedUser = Depends(require_roles("administrador")),
    service: AdminService = Depends(get_admin_service),
) -> dict:
    return service.update_report_status(report_id, payload.estado)


@router.post("/analytics/sync")
def sync_global_analytics(
    _admin: AuthenticatedUser = Depends(require_roles("administrador")),
    pg_db: PostgresDatabase = Depends(get_postgres_db),
    mongo_db: MongoDatabase = Depends(get_mongo_db),
    settings: Settings = Depends(get_settings),
) -> dict:
    return AnalyticsService(
        pg_db=pg_db, mongo_db=mongo_db, charts_dir=settings.charts_dir
    ).sync_and_generate(owner_id=None)


@router.get("/analytics/charts/{chart_name}")
def get_global_chart(
    chart_name: str,
    _admin: AuthenticatedUser = Depends(require_roles("administrador")),
    settings: Settings = Depends(get_settings),
) -> FileResponse:
    safe_name = Path(chart_name).name
    chart_path = Path(settings.charts_dir) / safe_name
    if not chart_path.is_file():
        raise NotFoundError(f"Gráfica global no encontrada: {safe_name}")
    return FileResponse(chart_path, media_type="image/png")


@router.get("/analytics/exports/{file_name}")
def download_global_export(
    file_name: str,
    _admin: AuthenticatedUser = Depends(require_roles("administrador")),
    settings: Settings = Depends(get_settings),
) -> FileResponse:
    safe_name = Path(file_name).name
    media_type = ALLOWED_EXPORTS.get(safe_name)
    if media_type is None:
        raise NotFoundError(f"Archivo no permitido: {safe_name}")
    export_path = Path(settings.charts_dir) / safe_name
    if not export_path.is_file():
        raise NotFoundError(f"Archivo global no generado aún: {safe_name}")
    return FileResponse(export_path, media_type=media_type, filename=safe_name)
