from datetime import UTC, datetime
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

from app.db.mongo import MongoDatabase
from app.db.postgres import PostgresDatabase


class AnalyticsService:
    """Pipeline OLAP: PostgreSQL -> pandas -> MongoDB y gráficas."""

    def __init__(
        self, pg_db: PostgresDatabase, mongo_db: MongoDatabase, charts_dir: str
    ) -> None:
        self._pg_db = pg_db
        self._mongo_db = mongo_db
        self._charts_dir = Path(charts_dir)

    def fetch_rental_dataframe(self) -> pd.DataFrame:
        with self._pg_db.transaction() as cur:
            cur.execute(
                """
                SELECT
                    r.id_renta,
                    r.zona,
                    c.nombre AS categoria,
                    r.fecha_inicio,
                    r.monto_total,
                    r.estado
                FROM renta r
                JOIN articulo a ON a.id_articulo = r.id_articulo AND a.zona = r.zona
                JOIN categoria c ON c.id_categoria = a.id_categoria
                """
            )
            rows = cur.fetchall()

        if not rows:
            return pd.DataFrame(
                columns=[
                    "id_renta",
                    "zona",
                    "categoria",
                    "fecha_inicio",
                    "monto_total",
                    "estado",
                ]
            )
        df = pd.DataFrame(rows)
        df["monto_total"] = pd.to_numeric(df["monto_total"], errors="coerce").fillna(
            0.0
        )
        df["fecha_inicio"] = pd.to_datetime(df["fecha_inicio"])
        return df

    def compute_aggregates(self, df: pd.DataFrame) -> dict:
        active = df[df["estado"] != "cancelada"].copy()
        if active.empty:
            return {
                "total_rentas": 0,
                "ingresos_totales": 0.0,
                "por_zona": [],
                "por_categoria": [],
                "tendencia_mensual": [],
            }

        by_zone = (
            active.groupby("zona", as_index=False)
            .agg(rentas=("id_renta", "count"), ingresos=("monto_total", "sum"))
            .sort_values("ingresos", ascending=False)
        )
        by_cat = (
            active.groupby("categoria", as_index=False)
            .agg(rentas=("id_renta", "count"), ingresos=("monto_total", "sum"))
            .sort_values("rentas", ascending=False)
        )
        active["mes"] = active["fecha_inicio"].dt.to_period("M").astype(str)
        monthly = (
            active.groupby("mes", as_index=False)
            .agg(rentas=("id_renta", "count"), ingresos=("monto_total", "sum"))
            .sort_values("mes")
        )

        return {
            "total_rentas": int(len(active)),
            "ingresos_totales": round(float(active["monto_total"].sum()), 2),
            "por_zona": by_zone.to_dict(orient="records"),
            "por_categoria": by_cat.to_dict(orient="records"),
            "tendencia_mensual": monthly.to_dict(orient="records"),
        }

    def generate_charts(self, summary: dict) -> list[str]:
        self._charts_dir.mkdir(parents=True, exist_ok=True)
        generated: list[str] = []

        # Gráfica 1: Ingresos por zona
        fig, ax = plt.subplots(figsize=(7, 4))
        zonas = [r["zona"] for r in summary["por_zona"]] or ["Sin datos"]
        ingresos_z = [r["ingresos"] for r in summary["por_zona"]] or [0]
        ax.bar(zonas, ingresos_z, color=["#2563EB", "#0D9488", "#D97706"][: len(zonas)])
        ax.set_title("Ingresos por Zona Operativa (Aguascalientes)")
        ax.set_ylabel("MXN")
        fig.tight_layout()
        p1 = self._charts_dir / "ingresos_por_zona.png"
        fig.savefig(p1)
        plt.close(fig)
        generated.append(p1.name)

        # Gráfica 2: Rentas por categoría
        fig, ax = plt.subplots(figsize=(8, 4))
        cats = [r["categoria"] for r in summary["por_categoria"]] or ["Sin datos"]
        rentas_c = [r["rentas"] for r in summary["por_categoria"]] or [0]
        ax.barh(cats, rentas_c, color="#4F46E5")
        ax.set_title("Demanda de Rentas por Categoría")
        ax.set_xlabel("Número de rentas")
        fig.tight_layout()
        p2 = self._charts_dir / "rentas_por_categoria.png"
        fig.savefig(p2)
        plt.close(fig)
        generated.append(p2.name)

        # Gráfica 3: Tendencia mensual de ingresos
        fig, ax = plt.subplots(figsize=(9, 4))
        meses = [r["mes"] for r in summary["tendencia_mensual"]] or ["N/A"]
        ingresos_m = [r["ingresos"] for r in summary["tendencia_mensual"]] or [0]
        ax.plot(meses, ingresos_m, marker="o", color="#059669", linewidth=2)
        ax.set_title("Tendencia Mensual de Ingresos")
        ax.set_ylabel("MXN")
        ax.tick_params(axis="x", rotation=45)
        fig.tight_layout()
        p3 = self._charts_dir / "tendencia_mensual.png"
        fig.savefig(p3)
        plt.close(fig)
        generated.append(p3.name)

        return generated

    def sync_and_generate(self) -> dict:
        df = self.fetch_rental_dataframe()
        summary = self.compute_aggregates(df)
        charts = self.generate_charts(summary)

        doc = {
            **summary,
            "charts": charts,
            "generated_at": datetime.now(UTC).isoformat(),
        }
        db = self._mongo_db.get_database()
        db["analytics_snapshots"].insert_one(dict(doc))
        return doc

    def get_latest_summary(self) -> dict:
        db = self._mongo_db.get_database()
        doc = db["analytics_snapshots"].find_one(
            {}, {"_id": 0}, sort=[("generated_at", -1)]
        )
        if doc is None:
            return {
                "total_rentas": 0,
                "ingresos_totales": 0.0,
                "por_zona": [],
                "por_categoria": [],
                "tendencia_mensual": [],
                "charts": [],
                "generated_at": None,
            }
        return doc
