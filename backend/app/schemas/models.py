from datetime import date, datetime
from decimal import Decimal
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, Field

ZonaType = Literal["Norte", "Centro", "Sur"]


class RegisterRequest(BaseModel):
    nombre: str = Field(min_length=2, max_length=80)
    apellido: str = Field(min_length=2, max_length=80)
    correo: str = Field(min_length=5, max_length=150)
    telefono: str = Field(min_length=7, max_length=25)
    direccion: str = ""
    zona: ZonaType = "Centro"
    password: str = Field(min_length=8, max_length=128)
    rol: Literal["arrendatario", "arrendador"] = "arrendatario"


class LoginRequest(BaseModel):
    correo: str
    password: str


class TokenResponse(BaseModel):
    access_token: str
    token_type: Literal["bearer"] = "bearer"
    role: str
    user_id: int
    zona: ZonaType


class ProductOut(BaseModel):
    id: str
    name: str
    category: str
    price_per_day: float
    location: str
    zona: ZonaType = "Centro"
    rating: float = 0.0
    image_url: str = ""
    image_urls: list[str] = Field(default_factory=list)
    is_popular: bool = False
    description: str = ""
    deposit: float = 0.0
    condition: str = "Buen estado"
    is_available: bool = True


class ProductCreate(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    category: str = "party"
    price_per_day: float = Field(gt=0)
    location: str = Field(min_length=3, max_length=150)
    zona: ZonaType = "Centro"
    description: str = ""
    deposit: float = Field(default=0.0, ge=0)
    condition: str = "Buen estado"
    is_available: bool = True
    is_popular: bool = False
    image_url: str = ""
    image_urls: list[str] = Field(default_factory=list, max_length=6)


class RentalCreate(BaseModel):
    id_articulo: int
    zona: ZonaType
    fecha_inicio: date
    fecha_fin: date


class RentalStatusUpdate(BaseModel):
    estado: Literal["pendiente", "confirmada", "en_curso", "finalizada", "cancelada"]


class RentalOut(BaseModel):
    id_renta: int
    id_usuario: int
    id_articulo: int
    zona: ZonaType
    fecha_inicio: date
    fecha_fin: date
    precio_dia_pactado: float
    monto_total: float
    estado: str
    fecha_registro: datetime | None = None


class PaymentCreate(BaseModel):
    id_renta: int
    zona: ZonaType
    monto: float = Field(gt=0)
    metodo_pago: Literal["tarjeta", "spei", "efectivo", "oxxo"]


class ShipmentCreate(BaseModel):
    id_renta: int
    zona: ZonaType
    tipo_envio: Literal["domicilio", "recoleccion_sucursal"]
    direccion: str = Field(min_length=5)
    costo: float = Field(default=0.0, ge=0)


class ReviewCreate(BaseModel):
    id_renta: int
    zona: ZonaType
    calificacion: int = Field(ge=1, le=5)
    comentario: str = ""


class ReportCreate(BaseModel):
    solicitud: UUID | None = None
    id_renta: int
    zona: ZonaType
    tipo: Literal["dano_articulo", "retraso_entrega", "cobro_indebido", "otro"]
    descripcion: str = Field(min_length=5)


class CheckoutLine(RentalCreate):
    cantidad: int = Field(ge=1, le=999)


class CheckoutRequest(BaseModel):
    solicitud: UUID
    items: list[CheckoutLine] = Field(min_length=1, max_length=100)
    metodo_pago: Literal["tarjeta", "spei", "efectivo", "oxxo"]
    tipo_envio: Literal["domicilio", "recoleccion_sucursal"]
    direccion: str = Field(min_length=5, max_length=500)
    zona_entrega: ZonaType = "Centro"
    instrucciones: str = Field(default="", max_length=1000)
    total: Decimal = Field(gt=0)


class ShipmentTransition(BaseModel):
    estado: Literal[
        "en_camino",
        "listo_para_recoger",
        "entregado",
        "devolucion_en_camino",
        "devolucion_recibida",
        "finalizada",
    ]
    guia_devolucion: str = Field(default="", max_length=120)
