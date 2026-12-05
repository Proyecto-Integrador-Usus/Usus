from pathlib import Path

from fastapi import APIRouter, Depends
from fastapi.responses import FileResponse

from app.api.deps import get_mongo_db, get_postgres_db
from app.core.config import Settings, get_settings
from app.core.exceptions import NotFoundError
from app.core.security import AuthenticatedUser, get_current_user
from app.db.mongo import MongoDatabase
from app.db.postgres import PostgresDatabase
from app.services.analytics_service import AnalyticsService

router = APIRouter(prefix="/api/v1/analytics", tags=["Analítica OLAP"])


def get_analytics_service(
    pg_db: PostgresDatabase = Depends(get_postgres_db),
    mongo_db: MongoDatabase = Depends(get_mongo_db),
    settings: Settings = Depends(get_settings),
) -> AnalyticsService:
    return AnalyticsService(
        pg_db=pg_db, mongo_db=mongo_db, charts_dir=settings.charts_dir
    )


@router.post("/sync")
def sync_analytics(
    user: AuthenticatedUser = Depends(get_current_user),
    service: AnalyticsService = Depends(get_analytics_service),
) -> dict:
    return service.sync_and_generate(owner_id=user.user_id)


@router.get("/summary")
def get_summary(
    user: AuthenticatedUser = Depends(get_current_user),
    service: AnalyticsService = Depends(get_analytics_service),
) -> dict:
    return service.get_latest_summary(owner_id=user.user_id)


@router.get("/charts/{chart_name}")
def get_chart(
    chart_name: str,
    user: AuthenticatedUser = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
) -> FileResponse:
    safe_name = Path(chart_name).name
    chart_path = Path(settings.charts_dir) / f"owner_{user.user_id}" / safe_name
    if not chart_path.is_file():
        raise NotFoundError(f"Gráfica no encontrada: {safe_name}")
    return FileResponse(chart_path, media_type="image/png")


ALLOWED_EXPORTS = {
    "resumen_analitica.json": "application/json",
    "ingresos_por_zona.csv": "text/csv; charset=utf-8",
}


@router.get("/exports/{file_name}")
def download_export(
    file_name: str,
    user: AuthenticatedUser = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
) -> FileResponse:
    safe_name = Path(file_name).name
    media_type = ALLOWED_EXPORTS.get(safe_name)
    if media_type is None:
        raise NotFoundError(f"Archivo no permitido: {safe_name}")
    export_path = Path(settings.charts_dir) / f"owner_{user.user_id}" / safe_name
    if not export_path.is_file():
        raise NotFoundError(f"Archivo no generado aún: {safe_name}")
    return FileResponse(export_path, media_type=media_type, filename=safe_name)
