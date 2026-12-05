from app.services.routing_service import RoutingService, classify_aguascalientes_zone


def test_classify_aguascalientes_zones() -> None:
    assert classify_aguascalientes_zone(21.925) == "Norte"
    assert classify_aguascalientes_zone(21.882) == "Centro"
    assert classify_aguascalientes_zone(21.845) == "Sur"


def test_estimate_route_coordinates() -> None:
    service = RoutingService(google_api_key="")
    res = service.estimate_route(
        address="Hacienda Nueva 42, Haciendas de Aguascalientes",
        lat=21.8485,
        lng=-102.2735,
    )
    assert res["zona"] == "Sur"
    assert res["zona_label"] == "Zona Sur"
    assert res["distance_km"] > 0
    assert res["duration_minutes"] >= 5
    assert len(res["polyline"]) >= 2
