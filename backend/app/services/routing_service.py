"""Geocodificación, zonificación de Aguascalientes (Norte/Centro/Sur) y rutas."""

from __future__ import annotations

import json
import logging
import math
import urllib.parse
import urllib.request
from dataclasses import dataclass

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class ZoneDepot:
    name: str
    label: str
    lat: float
    lng: float


DEPOTS: dict[str, ZoneDepot] = {
    "Norte": ZoneDepot("Norte", "Zona Norte", 21.9235, -102.3015),
    "Centro": ZoneDepot("Centro", "Zona Centro", 21.8818, -102.2916),
    "Sur": ZoneDepot("Sur", "Zona Sur", 21.8445, -102.2835),
}

_FALLBACK_KEYWORDS: tuple[tuple[str, str, float, float], ...] = (
    ("bosques", "Norte", 21.9185, -102.3080),
    ("trojes", "Norte", 21.9320, -102.3125),
    ("pocitos", "Norte", 21.9280, -102.3230),
    ("pulgas pandas", "Norte", 21.9260, -102.2840),
    ("norte", "Norte", 21.9210, -102.3010),
    ("pilar blanco", "Sur", 21.8425, -102.2855),
    ("haciendas", "Sur", 21.8485, -102.2735),
    ("hacienda", "Sur", 21.8485, -102.2735),
    ("cantera", "Sur", 21.8560, -102.3220),
    ("ojo de agua", "Sur", 21.8605, -102.2790),
    ("asuncion", "Sur", 21.8520, -102.2890),
    ("asunción", "Sur", 21.8520, -102.2890),
    ("sur", "Sur", 21.8460, -102.2840),
    ("altavista", "Centro", 21.8865, -102.3065),
    ("san marcos", "Centro", 21.8780, -102.2995),
    ("gremial", "Centro", 21.8895, -102.2870),
    ("centro", "Centro", 21.8818, -102.2916),
)


def classify_aguascalientes_zone(lat: float) -> str:
    """Divide Aguascalientes en 3 zonas operativas por latitud."""
    if lat >= 21.905:
        return "Norte"
    if lat >= 21.865:
        return "Centro"
    return "Sur"


def _haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lng = math.radians(lng2 - lng1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(d_lng / 2) ** 2
    )
    return 2 * r * math.asin(math.sqrt(a))


def _decode_polyline(encoded: str) -> list[list[float]]:
    points: list[list[float]] = []
    index = 0
    lat = 0
    lng = 0
    while index < len(encoded):
        for is_lng in (False, True):
            shift = 0
            result = 0
            while True:
                b = ord(encoded[index]) - 63
                index += 1
                result |= (b & 0x1F) << shift
                shift += 5
                if b < 0x20:
                    break
            delta = ~(result >> 1) if (result & 1) else (result >> 1)
            if is_lng:
                lng += delta
            else:
                lat += delta
        points.append([lat / 1e5, lng / 1e5])
    return points


class RoutingService:
    """Calcula zona, ruta y tiempo estimado usando Google Maps o respaldo OSRM."""

    def __init__(self, google_api_key: str = "") -> None:
        self._google_key = google_api_key.strip()

    @staticmethod
    def _http_get_json(url: str, headers: dict[str, str] | None = None) -> dict | list:
        if not url.startswith("https://"):
            raise ValueError("Solo se permiten consultas HTTPS")
        req = urllib.request.Request(url, headers=headers or {})
        with urllib.request.urlopen(req, timeout=5) as resp:  # nosec B310
            return json.loads(resp.read().decode("utf-8"))

    def geocode_address(self, address: str) -> tuple[float, float, str, str]:
        cleaned = address.strip()
        if self._google_key:
            try:
                q = urllib.parse.quote(f"{cleaned}, Aguascalientes, Mexico")
                url = (
                    "https://maps.googleapis.com/maps/api/geocode/json"
                    f"?address={q}&key={urllib.parse.quote(self._google_key)}"
                )
                data = self._http_get_json(url)
                if isinstance(data, dict) and data.get("results"):
                    first = data["results"][0]
                    loc = first["geometry"]["location"]
                    return (
                        float(loc["lat"]),
                        float(loc["lng"]),
                        str(first.get("formatted_address", cleaned)),
                        "google_maps",
                    )
            except Exception as exc:
                logger.warning("Google Geocoding fallback: %s", exc)

        try:
            q = urllib.parse.quote(f"{cleaned}, Aguascalientes, Mexico")
            url = (
                "https://nominatim.openstreetmap.org/search"
                f"?q={q}&format=json&limit=1"
            )
            data = self._http_get_json(
                url, headers={"User-Agent": "UsusApp/1.0 (Aguascalientes)"}
            )
            if isinstance(data, list) and data:
                first = data[0]
                return (
                    float(first["lat"]),
                    float(first["lon"]),
                    str(first.get("display_name", cleaned)),
                    "openstreetmap",
                )
        except Exception as exc:
            logger.warning("Nominatim geocoding fallback: %s", exc)

        lowered = cleaned.lower()
        for keyword, _zone, lat, lng in _FALLBACK_KEYWORDS:
            if keyword in lowered:
                return lat, lng, f"{cleaned}, Aguascalientes", "ags_local"
        return 21.8818, -102.2916, f"{cleaned}, Aguascalientes", "ags_local"

    def estimate_route(
        self,
        address: str = "",
        lat: float | None = None,
        lng: float | None = None,
        origin_address: str = "",
        origin_lat: float | None = None,
        origin_lng: float | None = None,
    ) -> dict:
        if lat is not None and lng is not None:
            dest_lat, dest_lng = float(lat), float(lng)
            formatted = address.strip() or f"{dest_lat:.4f}, {dest_lng:.4f}"
            provider = "coordinates"
        else:
            dest_lat, dest_lng, formatted, provider = self.geocode_address(address)

        zone = classify_aguascalientes_zone(dest_lat)
        depot = DEPOTS[zone]

        if origin_lat is not None and origin_lng is not None:
            orig_lat, orig_lng = float(origin_lat), float(origin_lng)
            orig_label = origin_address.strip() or "Ubicación del artículo"
        elif origin_address.strip():
            raw_orig = origin_address.strip()
            o_lat, o_lng, _o_fmt, _ = self._parse_or_geocode_origin(raw_orig, depot)
            orig_lat, orig_lng = o_lat, o_lng
            orig_label = f"Artículo ({raw_orig})"
        else:
            orig_lat, orig_lng = depot.lat, depot.lng
            orig_label = f"Centro operativo {depot.label}"

        if self._google_key:
            try:
                url = (
                    "https://maps.googleapis.com/maps/api/directions/json"
                    f"?origin={orig_lat},{orig_lng}"
                    f"&destination={dest_lat},{dest_lng}"
                    f"&mode=driving&language=es"
                    f"&key={urllib.parse.quote(self._google_key)}"
                )
                data = self._http_get_json(url)
                if isinstance(data, dict) and data.get("routes"):
                    route = data["routes"][0]
                    leg = route["legs"][0]
                    dist_km = round(leg["distance"]["value"] / 1000.0, 1)
                    dur_min = max(5, round(leg["duration"]["value"] / 60.0))
                    poly = _decode_polyline(
                        route.get("overview_polyline", {}).get("points", "")
                    )
                    return {
                        "zona": zone,
                        "zona_label": depot.label,
                        "formatted_address": formatted,
                        "lat": dest_lat,
                        "lng": dest_lng,
                        "origin_label": orig_label,
                        "origin_lat": orig_lat,
                        "origin_lng": orig_lng,
                        "distance_km": dist_km,
                        "duration_minutes": dur_min,
                        "eta_text": f"{dur_min} min · {dist_km} km",
                        "polyline": poly
                        or [[orig_lat, orig_lng], [dest_lat, dest_lng]],
                        "provider": "google_maps",
                    }
            except Exception as exc:
                logger.warning("Google Directions fallback: %s", exc)

        try:
            url = (
                "https://router.project-osrm.org/route/v1/driving/"
                f"{orig_lng},{orig_lat};{dest_lng},{dest_lat}"
                "?overview=simplified&geometries=geojson"
            )
            data = self._http_get_json(url)
            if isinstance(data, dict) and data.get("routes"):
                route = data["routes"][0]
                dist_km = round(float(route["distance"]) / 1000.0, 1)
                dur_min = max(6, round(float(route["duration"]) / 60.0) + 5)
                coords = route.get("geometry", {}).get("coordinates", [])
                poly = [[float(c[1]), float(c[0])] for c in coords]
                return {
                    "zona": zone,
                    "zona_label": depot.label,
                    "formatted_address": formatted,
                    "lat": dest_lat,
                    "lng": dest_lng,
                    "origin_label": orig_label,
                    "origin_lat": orig_lat,
                    "origin_lng": orig_lng,
                    "distance_km": dist_km,
                    "duration_minutes": dur_min,
                    "eta_text": f"{dur_min} min · {dist_km} km",
                    "polyline": poly
                    or [[orig_lat, orig_lng], [dest_lat, dest_lng]],
                    "provider": f"{provider}+osrm",
                }
        except Exception as exc:
            logger.warning("OSRM routing fallback: %s", exc)

        air_km = _haversine_km(orig_lat, orig_lng, dest_lat, dest_lng)
        road_km = round(max(1.2, air_km * 1.32), 1)
        dur_min = max(8, round((road_km / 28.0) * 60.0) + 5)
        mid_lat = (orig_lat + dest_lat) / 2 + 0.002
        mid_lng = (orig_lng + dest_lng) / 2 - 0.002
        return {
            "zona": zone,
            "zona_label": depot.label,
            "formatted_address": formatted,
            "lat": dest_lat,
            "lng": dest_lng,
            "origin_label": orig_label,
            "origin_lat": orig_lat,
            "origin_lng": orig_lng,
            "distance_km": road_km,
            "duration_minutes": dur_min,
            "eta_text": f"{dur_min} min · {road_km} km",
            "polyline": [
                [orig_lat, orig_lng],
                [mid_lat, mid_lng],
                [dest_lat, dest_lng],
            ],
            "provider": provider,
        }

    def _parse_or_geocode_origin(
        self, raw_origin: str, fallback_depot: ZoneDepot
    ) -> tuple[float, float, str, str]:
        import re

        m = re.search(r"\((-?\d+\.\d+),\s*(-?\d+\.\d+)\)", raw_origin)
        if m:
            return float(m.group(1)), float(m.group(2)), raw_origin, "coords"
        try:
            return self.geocode_address(raw_origin)
        except Exception:
            return (
                fallback_depot.lat,
                fallback_depot.lng,
                raw_origin,
                "depot_fallback",
            )
