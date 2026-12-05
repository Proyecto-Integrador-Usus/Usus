"""Chatbot de asistencia para usuarios de USUS."""

from dataclasses import dataclass


@dataclass(frozen=True)
class _Intent:
    keywords: tuple[str, ...]
    reply: str
    suggestions: tuple[str, ...]


_INTENTS: tuple[_Intent, ...] = (
    _Intent(
        keywords=("cupon", "cupón", "descuento", "50", "10 minutos", "usus50"),
        reply=(
            "Cuando navegas más de 10 minutos en Usus con tu sesión iniciada, "
            "desbloqueas automáticamente el cupón USUS50 por $50 MXN de descuento "
            "para tu próxima renta. Puedes ver tu progreso en la sección Cupones "
            "y aplicarlo directamente al confirmar tu pago en el carrito."
        ),
        suggestions=(
            "¿Cómo aplico mi cupón?",
            "¿Cómo rentar un artículo?",
            "Métodos de pago",
        ),
    ),
    _Intent(
        keywords=("rentar", "renta", "fechas", "carrito", "dias", "días"),
        reply=(
            "Para rentar: 1) Abre el artículo en el catálogo, 2) Elige fecha de "
            "inicio y último día (incluye ambos días), 3) Selecciona envío o "
            "recolección, y 4) Agrégalo al carrito para pagar. No puedes rentar "
            "artículos publicados por tu propia cuenta."
        ),
        suggestions=(
            "¿Puedo recoger en persona?",
            "¿Puedo modificar días?",
            "Cupones de descuento",
        ),
    ),
    _Intent(
        keywords=(
            "recoger",
            "recoleccion",
            "recolección",
            "envio",
            "envío",
            "domicilio",
            "entrega",
        ),
        reply=(
            "Ofrecemos envío a domicilio en Aguascalientes (Centro, Norte y Sur) "
            "o recolección directa en el punto indicado por el arrendador cuando "
            "está activo. En 'Lo que pedí en renta' sigues cada etapa y confirmas "
            "cuando recibes o devuelves el artículo."
        ),
        suggestions=(
            "¿Cómo devuelvo un artículo?",
            "¿Cómo reporto un problema?",
            "¿Cómo rentar?",
        ),
    ),
    _Intent(
        keywords=(
            "modificar",
            "extender",
            "cancelar",
            "devolver",
            "devolucion",
            "devolución",
        ),
        reply=(
            "Desde 'Lo que pedí en renta' abre tu pedido para ver su seguimiento. "
            "En preparación puedes cancelar o ajustar días; cuando ya está "
            "entregado puedes extender días o iniciar la devolución para que el "
            "dueño confirme la recepción."
        ),
        suggestions=(
            "¿Cómo dejo una reseña?",
            "¿Cómo reporto un problema?",
            "Términos de garantía",
        ),
    ),
    _Intent(
        keywords=(
            "pago",
            "pagar",
            "tarjeta",
            "spei",
            "oxxo",
            "efectivo",
            "deposito",
            "depósito",
        ),
        reply=(
            "Aceptamos tarjeta, transferencia SPEI y efectivo en OXXO o contra "
            "entrega. Si el artículo requiere depósito en garantía, se muestra "
            "desglosado antes de confirmar y se reembolsa al devolverlo bien."
        ),
        suggestions=(
            "Cupones de descuento",
            "¿Cómo rentar un artículo?",
            "Facturación",
        ),
    ),
    _Intent(
        keywords=(
            "reporte",
            "reportar",
            "daño",
            "dano",
            "problema",
            "incidencia",
            "resena",
            "reseña",
        ),
        reply=(
            "Si tuviste un problema, entra a 'Lo que pedí en renta', abre la "
            "renta y toca 'Reportar'. El reporte llega privado a 'Reportes "
            "recibidos' del dueño. Al finalizar la renta puedes dejar reseña."
        ),
        suggestions=(
            "¿Dónde veo mis reportes?",
            "¿Cómo devuelvo un artículo?",
            "Seguridad de cuenta",
        ),
    ),
    _Intent(
        keywords=(
            "publicar",
            "poner en renta",
            "subir",
            "foto",
            "camara",
            "cámara",
            "grafica",
            "gráfica",
        ),
        reply=(
            "Toca 'Publicar artículo', agrega fotos, precio por día, zona y si "
            "permites recolección. Edita en 'Lo que puse en renta', gestiona en "
            "'Mis artículos que otros rentaron' y revisa 'Analítica y gráficas'."
        ),
        suggestions=(
            "¿Cómo veo mis ingresos?",
            "¿Dónde veo reportes recibidos?",
            "Cupones de descuento",
        ),
    ),
    _Intent(
        keywords=(
            "seguridad",
            "privacidad",
            "datos",
            "contraseña",
            "cifrado",
            "quienes",
            "quiénes",
        ),
        reply=(
            "Usus protege tu cuenta con Argon2id, sesiones JWT, cifrado de "
            "teléfono (Fernet) y tráfico HTTPS sobre red segura. Tus reportes "
            "y analíticas de ingresos son privados para tu cuenta."
        ),
        suggestions=(
            "¿Cómo rentar un artículo?",
            "¿Cómo publicar un artículo?",
            "Cupones de descuento",
        ),
    ),
)

_DEFAULT_SUGGESTIONS = (
    "¿Cómo rentar un artículo?",
    "Cupones de descuento",
    "¿Cómo reporto un problema?",
    "¿Cómo publicar un artículo?",
)


def answer_question(message: str) -> dict:
    text = message.strip().lower()
    if not text:
        return {
            "reply": (
                "Hola, soy el asistente virtual de Usus. Puedo ayudarte con "
                "rentas, envíos, cupones de $50 MXN, pagos, reportes o "
                "publicación de artículos."
            ),
            "suggestions": list(_DEFAULT_SUGGESTIONS),
        }

    for intent in _INTENTS:
        if any(kw in text for kw in intent.keywords):
            return {
                "reply": intent.reply,
                "suggestions": list(intent.suggestions),
            }

    return {
        "reply": (
            "Puedo orientarte sobre: cómo rentar y elegir fechas, recolección o "
            "envío, cupones USUS50 ($50 MXN por 10 min navegando), pagos, "
            "devoluciones, reportes o cómo publicar tus artículos."
        ),
        "suggestions": list(_DEFAULT_SUGGESTIONS),
    }
