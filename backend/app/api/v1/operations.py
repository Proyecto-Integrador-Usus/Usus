from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, Field

from app.api.deps import get_mongo_db, get_operations_repo
from app.core.config import Settings, get_settings
from app.core.security import AuthenticatedUser, get_current_user, require_roles
from app.db.mongo import MongoDatabase
from app.repositories.operations_repository import OperationsRepository
from app.schemas.models import (
    PaymentCreate,
    ReportCreate,
    ReviewCreate,
    ShipmentCreate,
    ShipmentTransition,
)
from app.services.chatbot_service import answer_question
from app.services.coupons_service import CouponsService
from app.services.routing_service import DEPOTS, RoutingService

router = APIRouter(prefix="/api/v1", tags=["Operaciones"])


@router.post("/payments", status_code=status.HTTP_201_CREATED)
def create_payment(
    payload: PaymentCreate,
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_payment(user.user_id, payload)


@router.post("/shipments", status_code=status.HTTP_201_CREATED)
def create_shipment(
    payload: ShipmentCreate,
    _user: AuthenticatedUser = Depends(require_roles("arrendador", "administrador")),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_shipment(_user, payload)


@router.post("/reviews", status_code=status.HTTP_201_CREATED)
def create_review(
    payload: ReviewCreate,
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_review(user.user_id, payload)


@router.post("/reports", status_code=status.HTTP_201_CREATED)
def create_report(
    payload: ReportCreate,
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.create_report(user.user_id, payload)


@router.get("/payments")
def my_payments(
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> list[dict]:
    return repo.my_payments(user.user_id)


@router.get("/shipments")
def my_shipments(
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> list[dict]:
    return repo.my_shipments(user.user_id)


@router.post("/shipments/{shipment_id}/status")
def advance_shipment(
    shipment_id: int,
    data: ShipmentTransition,
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> dict:
    return repo.advance_shipment(
        shipment_id, user, data.estado, data.guia_devolucion
    )


@router.get("/products/{product_id}/reviews")
def product_reviews(
    product_id: int,
    repo: OperationsRepository = Depends(get_operations_repo),
) -> list[dict]:
    return repo.product_reviews(product_id)


@router.get("/reports/owner")
def owner_reports(
    user: AuthenticatedUser = Depends(get_current_user),
    repo: OperationsRepository = Depends(get_operations_repo),
) -> list[dict]:
    return repo.owner_reports(user.user_id)


class HeartbeatRequest(BaseModel):
    seconds: int = Field(default=30, ge=1, le=300)


class ChatRequest(BaseModel):
    message: str = Field(default="", max_length=500)


@router.get("/coupons/me")
def my_coupon_status(
    user: AuthenticatedUser = Depends(get_current_user),
    mongo_db: MongoDatabase = Depends(get_mongo_db),
) -> dict:
    return CouponsService(mongo_db).get_status(user.user_id)


@router.post("/coupons/heartbeat")
def coupon_heartbeat(
    payload: HeartbeatRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    mongo_db: MongoDatabase = Depends(get_mongo_db),
) -> dict:
    return CouponsService(mongo_db).record_browsing(user.user_id, payload.seconds)


@router.post("/coupons/redeem")
def redeem_coupon(
    user: AuthenticatedUser = Depends(get_current_user),
    mongo_db: MongoDatabase = Depends(get_mongo_db),
) -> dict:
    return CouponsService(mongo_db).redeem(user.user_id)


@router.post("/support/chat")
def support_chat(payload: ChatRequest) -> dict:
    return answer_question(payload.message)


class RouteEstimateRequest(BaseModel):
    address: str = Field(default="", max_length=240)
    lat: float | None = Field(default=None, ge=-90, le=90)
    lng: float | None = Field(default=None, ge=-180, le=180)
    origin_address: str = Field(default="", max_length=240)
    origin_lat: float | None = Field(default=None, ge=-90, le=90)
    origin_lng: float | None = Field(default=None, ge=-180, le=180)


@router.get("/routing/zones")
def routing_zones() -> list[dict]:
    return [
        {
            "zona": d.name,
            "label": d.label,
            "lat": d.lat,
            "lng": d.lng,
        }
        for d in DEPOTS.values()
    ]


@router.post("/routing/estimate")
def estimate_route(
    payload: RouteEstimateRequest,
    settings: Settings = Depends(get_settings),
) -> dict:
    service = RoutingService(google_api_key=settings.google_maps_api_key)
    return service.estimate_route(
        address=payload.address,
        lat=payload.lat,
        lng=payload.lng,
        origin_address=payload.origin_address,
        origin_lat=payload.origin_lat,
        origin_lng=payload.origin_lng,
    )
