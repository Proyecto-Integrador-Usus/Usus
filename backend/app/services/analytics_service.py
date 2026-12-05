import csv
import json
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

    def _dir_for(self, owner_id: int | None) -> Path:
        if owner_id is None:
            return self._charts_dir
        return self._charts_dir / f"owner_{owner_id}"

    def fetch_rental_dataframe(self, owner_id: int | None = None) -> pd.DataFrame:
        query = """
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
        params: tuple = ()
        if owner_id is not None:
            query += " WHERE a.id_propietario = %s"
            params = (owner_id,)

        with self._pg_db.transaction() as cur:
            cur.execute(query, params)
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

    @staticmethod
    def _style_axis(ax) -> None:
        ax.spines["top"].set_visible(False)
        ax.spines["right"].set_visible(False)
        ax.grid(axis="y", linestyle="--", alpha=0.25)

    def _chart_ingresos_zona(self, ax, summary: dict) -> None:
        zonas = [r["zona"] for r in summary["por_zona"]] or ["Sin datos"]
        ingresos = [float(r["ingresos"]) for r in summary["por_zona"]] or [0.0]
        palette = ["#3B2F2F", "#D4AF37", "#B08D57"]
        barras = ax.bar(zonas, ingresos, color=palette[: len(zonas)])
        ax.bar_label(barras, fmt="$%.0f", padding=3, fontsize=9)
        ax.set_ylim(0, max(ingresos, default=1) * 1.18 or 1)
        ax.set_title("Ingresos por Zona Operativa (Aguascalientes)", fontweight="bold")
        ax.set_ylabel("Ingresos (MXN)")
        self._style_axis(ax)

    def _chart_rentas_categoria(self, ax, summary: dict) -> None:
        cats = [r["categoria"] for r in summary["por_categoria"]] or ["Sin datos"]
        rentas = [int(r["rentas"]) for r in summary["por_categoria"]] or [0]
        barras = ax.barh(cats, rentas, color="#B08D57")
        ax.bar_label(barras, fmt="%.0f", padding=3, fontsize=9)
        ax.set_xlim(0, max(rentas, default=1) * 1.18 or 1)
        ax.set_title("Demanda de Rentas por Categoría", fontweight="bold")
        ax.set_xlabel("Número de rentas")
        ax.spines["top"].set_visible(False)
        ax.spines["right"].set_visible(False)
        ax.grid(axis="x", linestyle="--", alpha=0.25)

    def _chart_tendencia_mensual(self, ax, summary: dict) -> None:
        meses = [r["mes"] for r in summary["tendencia_mensual"]] or ["N/A"]
        ingresos = [float(r["ingresos"]) for r in summary["tendencia_mensual"]] or [0.0]
        ax.plot(meses, ingresos, marker="o", color="#2A9D8F", linewidth=2.2)
        ax.fill_between(meses, ingresos, color="#2A9D8F", alpha=0.12)
        for x, y in zip(meses, ingresos):
            ax.annotate(
                f"${y:,.0f}",
                (x, y),
                textcoords="offset points",
                xytext=(0, 7),
                ha="center",
                fontsize=8,
            )
        ax.set_ylim(0, max(ingresos, default=1) * 1.22 or 1)
        ax.set_title("Tendencia Mensual de Ingresos", fontweight="bold")
        ax.set_ylabel("Ingresos (MXN)")
        ax.tick_params(axis="x", rotation=35)
        self._style_axis(ax)

    def generate_charts(
        self, summary: dict, owner_id: int | None = None
    ) -> list[str]:
        target_dir = self._dir_for(owner_id)
        target_dir.mkdir(parents=True, exist_ok=True)
        specs = [
            ("ingresos_por_zona.png", (7, 4), self._chart_ingresos_zona),
            ("rentas_por_categoria.png", (8, 4), self._chart_rentas_categoria),
            ("tendencia_mensual.png", (9, 4), self._chart_tendencia_mensual),
        ]
        generated: list[str] = []
        for filename, size, drawer in specs:
            fig, ax = plt.subplots(figsize=size)
            drawer(ax, summary)
            fig.tight_layout()
            path = target_dir / filename
            fig.savefig(path, dpi=120)
            plt.close(fig)
            generated.append(filename)
        return generated

    def export_reports(
        self, summary: dict, owner_id: int | None = None
    ) -> dict[str, str]:
        """Exporta el resumen en JSON y el detalle por zona en CSV usando with open."""
        target_dir = self._dir_for(owner_id)
        target_dir.mkdir(parents=True, exist_ok=True)
        json_path = target_dir / "resumen_analitica.json"
        csv_path = target_dir / "ingresos_por_zona.csv"

        with open(json_path, "w", encoding="utf-8") as json_file:
            json.dump(summary, json_file, ensure_ascii=False, indent=2)

        with open(csv_path, "w", encoding="utf-8", newline="") as csv_file:
            writer = csv.DictWriter(csv_file, fieldnames=["zona", "rentas", "ingresos"])
            writer.writeheader()
            writer.writerows(summary.get("por_zona", []))

        return {"json": json_path.name, "csv": csv_path.name}

    def load_exported_reports(
        self, owner_id: int | None = None
    ) -> tuple[dict, list[dict[str, str]]]:
        """Lee los archivos JSON y CSV exportados usando with open."""
        target_dir = self._dir_for(owner_id)
        json_path = target_dir / "resumen_analitica.json"
        csv_path = target_dir / "ingresos_por_zona.csv"

        with open(json_path, "r", encoding="utf-8") as json_file:
            summary = json.load(json_file)

        with open(csv_path, "r", encoding="utf-8", newline="") as csv_file:
            rows = list(csv.DictReader(csv_file))

        return summary, rows

    def sync_and_generate(self, owner_id: int | None = None) -> dict:
        df = self.fetch_rental_dataframe(owner_id=owner_id)
        summary = self.compute_aggregates(df)
        charts = self.generate_charts(summary, owner_id=owner_id)
        exports = self.export_reports(summary, owner_id=owner_id)

        doc = {
            **summary,
            "owner_id": owner_id,
            "charts": charts,
            "exports": exports,
            "generated_at": datetime.now(UTC).isoformat(),
        }
        db = self._mongo_db.get_database()
        db["analytics_snapshots"].insert_one(dict(doc))
        return doc

    def get_latest_summary(self, owner_id: int | None = None) -> dict:
        db = self._mongo_db.get_database()
        query = {"owner_id": owner_id} if owner_id is not None else {}
        doc = db["analytics_snapshots"].find_one(
            query, {"_id": 0}, sort=[("generated_at", -1)]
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
