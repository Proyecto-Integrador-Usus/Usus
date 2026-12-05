from datetime import date
from pathlib import Path

import pandas as pd

from app.services.analytics_service import AnalyticsService


class FakeCollection:
    def __init__(self) -> None:
        self.docs: list[dict] = []

    def insert_one(self, doc: dict) -> None:
        self.docs.append(doc)

    def find_one(self, _query: dict, _proj: dict, sort=None):
        return self.docs[-1] if self.docs else None


class FakeMongoDB:
    def __init__(self) -> None:
        self.col = FakeCollection()

    def get_database(self) -> dict:
        return {"analytics_snapshots": self.col}


def test_analytics_aggregates_and_charts(tmp_path: Path) -> None:
    service = AnalyticsService(
        pg_db=None, mongo_db=FakeMongoDB(), charts_dir=str(tmp_path)
    )
    df = pd.DataFrame(
        [
            {
                "id_renta": 1,
                "zona": "Centro",
                "categoria": "Fiestas y eventos",
                "fecha_inicio": pd.Timestamp(date(2026, 10, 1)),
                "monto_total": 500.0,
                "estado": "finalizada",
            },
            {
                "id_renta": 2,
                "zona": "Norte",
                "categoria": "Audio y video",
                "fecha_inicio": pd.Timestamp(date(2026, 11, 1)),
                "monto_total": 420.0,
                "estado": "finalizada",
            },
            {
                "id_renta": 3,
                "zona": "Sur",
                "categoria": "Herramientas",
                "fecha_inicio": pd.Timestamp(date(2026, 11, 2)),
                "monto_total": 300.0,
                "estado": "cancelada",
            },
        ]
    )

    summary = service.compute_aggregates(df)
    assert summary["total_rentas"] == 2
    assert summary["ingresos_totales"] == 920.0
    assert {row["zona"] for row in summary["por_zona"]} == {"Norte", "Centro", "Sur"}

    charts = service.generate_charts(summary)
    assert charts == [
        "ingresos_por_zona.png",
        "rentas_por_categoria.png",
        "distribucion_estados.png",
    ]
    for name in charts:
        assert (tmp_path / name).is_file()

    owner_charts = service.generate_charts(summary, owner_id=42)
    assert owner_charts == [
        "ingresos_por_zona.png",
        "rentas_por_categoria.png",
    ]

    exports = service.export_reports(summary)
    assert exports == {"json": "resumen_analitica.json", "csv": "ingresos_por_zona.csv"}
    loaded_summary, loaded_rows = service.load_exported_reports()
    assert loaded_summary["total_rentas"] == 2
    assert len(loaded_rows) == 3
