from typing import Literal

from fastapi import APIRouter
from pydantic import BaseModel

router = APIRouter()


class HealthResponse(BaseModel):
    status: Literal["ok"]


@router.get("/health", tags=["Servicio"], summary="Comprobar el estado de la API")
async def health() -> HealthResponse:
    """Indica que el proceso de la API puede responder peticiones HTTP."""
    return HealthResponse(status="ok")
