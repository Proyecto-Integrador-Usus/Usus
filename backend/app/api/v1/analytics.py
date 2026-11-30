from pathlib import Path

from fastapi import APIRouter, Depends
from fastapi.responses import FileResponse

from app.api.deps import get_mongo_db, get_postgres_db
from app.core.config import Settings, get_settings
from app.core.exceptions import NotFoundError
from app.core.security import AuthenticatedUser, require_roles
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
    _admin: AuthenticatedUser = Depends(require_roles("administrador", "arrendador")),
    service: AnalyticsService = Depends(get_analytics_service),
) -> dict:
    return service.sync_and_generate()


@router.get("/summary")
def get_summary(service: AnalyticsService = Depends(get_analytics_service)) -> dict:
    return service.get_latest_summary()


@router.get("/charts/{chart_name}")
def get_chart(
    chart_name: str,
    settings: Settings = Depends(get_settings),
) -> FileResponse:
    safe_name = Path(chart_name).name
    chart_path = Path(settings.charts_dir) / safe_name
    if not chart_path.is_file():
        raise NotFoundError(f"Gráfica no encontrada: {safe_name}")
    return FileResponse(chart_path, media_type="image/png")
