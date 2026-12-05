"""Servicios de administración global: clúster, métricas, zonas y reportes."""

from __future__ import annotations

import json
import logging
import urllib.request

from app.core.exceptions import NotFoundError
from app.db.mongo import MongoDatabase
from app.db.postgres import PostgresDatabase

logger = logging.getLogger(__name__)

_PATRONI_ENDPOINTS = (
    "http://127.0.0.1:8008/cluster",
    "http://127.0.0.1:8009/cluster",
    "http://100.79.198.101:8008/cluster",
    "http://100.67.223.36:8008/cluster",
)


class AdminService:
    """Agrega métricas globales del sistema y estado de los nodos distribuidos."""

    def __init__(self, pg_db: PostgresDatabase, mongo_db: MongoDatabase) -> None:
        self._pg_db = pg_db
        self._mongo_db = mongo_db

    @staticmethod
    def fetch_cluster_nodes() -> list[dict]:
        for url in _PATRONI_ENDPOINTS:
            if not url.startswith(("http://", "https://")):
                continue
            try:
                req = urllib.request.Request(url)
                with urllib.request.urlopen(req, timeout=2) as resp:  # nosec B310
                    data = json.loads(resp.read().decode("utf-8"))
                    members = data.get("members", [])
                    if isinstance(members, list) and members:
                        return members
            except Exception as exc:
                logger.warning("Patroni endpoint no disponible (%s): %s", url, exc)
        return []

    def check_mongo_status(self) -> dict:
        try:
            db = self._mongo_db.get_database()
            db.command("ping")
            coupons_total = db["user_coupons"].count_documents({})
            coupons_unlocked = db["user_coupons"].count_documents({"unlocked": True})
            snapshots = db["analytics_snapshots"].count_documents({})
            return {
                "status": "online",
                "coupons_tracked": int(coupons_total),
                "coupons_unlocked": int(coupons_unlocked),
                "analytics_snapshots": int(snapshots),
            }
        except Exception as exc:
            logger.warning("Error consultando MongoDB en admin: %s", exc)
            return {
                "status": "offline",
                "coupons_tracked": 0,
                "coupons_unlocked": 0,
                "analytics_snapshots": 0,
            }

    def get_overview(self) -> dict:
        with self._pg_db.transaction() as cur:
            cur.execute(
                """
                SELECT
                    (SELECT COUNT(*) FROM usuario_privado) AS total_usuarios,
                    (SELECT COUNT(*) FROM articulo
                     WHERE eliminado_en IS NULL) AS total_articulos,
                    (SELECT COUNT(*) FROM renta) AS total_rentas,
                    (SELECT COUNT(*) FROM renta
                     WHERE estado IN ('activa', 'en_curso', 'reservada'))
                        AS rentas_activas,
                    (SELECT COALESCE(SUM(monto_total), 0) FROM renta
                     WHERE estado <> 'cancelada') AS ingresos_totales,
                    (SELECT COUNT(*) FROM pago) AS total_pagos,
                    (SELECT COUNT(*) FROM resena) AS total_resenas,
                    (SELECT COUNT(*) FROM reporte) AS total_reportes,
                    (SELECT COUNT(*) FROM reporte
                     WHERE estado = 'abierto') AS reportes_abiertos
                """
            )
            totals = dict(cur.fetchone() or {})
            totals["ingresos_totales"] = float(totals.get("ingresos_totales") or 0.0)

            cur.execute(
                """
                SELECT
                    a.zona,
                    COUNT(DISTINCT a.id_articulo) AS articulos,
                    COUNT(r.id_renta) AS rentas,
                    COALESCE(
                        SUM(CASE WHEN r.estado <> 'cancelada'
                            THEN r.monto_total ELSE 0 END),
                        0
                    ) AS ingresos
                FROM articulo a
                LEFT JOIN renta r
                    ON r.id_articulo = a.id_articulo AND r.zona = a.zona
                WHERE a.eliminado_en IS NULL
                GROUP BY a.zona
                ORDER BY a.zona
                """
            )
            zone_rows = {
                row["zona"]: {
                    "zona": row["zona"],
                    "articulos": int(row["articulos"]),
                    "rentas": int(row["rentas"]),
                    "ingresos": float(row["ingresos"]),
                }
                for row in cur.fetchall()
            }
            zones = [
                zone_rows.get(
                    z, {"zona": z, "articulos": 0, "rentas": 0, "ingresos": 0.0}
                )
                for z in ("Norte", "Centro", "Sur")
            ]

            cur.execute(
                """
                SELECT
                    rep.id_reporte, rep.id_renta, rep.zona, rep.tipo,
                    rep.descripcion, rep.fecha, rep.estado,
                    a.nombre AS articulo_nombre,
                    up.nombre AS reportante_nombre,
                    up.apellido AS reportante_apellido
                FROM reporte rep
                JOIN renta r ON r.id_renta = rep.id_renta AND r.zona = rep.zona
                JOIN articulo a
                    ON a.id_articulo = r.id_articulo AND a.zona = r.zona
                JOIN usuario_publico up ON up.id_usuario = rep.id_usuario
                ORDER BY rep.fecha DESC, rep.id_reporte DESC
                LIMIT 30
                """
            )
            reports = [dict(row) for row in cur.fetchall()]

        return {
            "totals": totals,
            "zones": zones,
            "nodes": self.fetch_cluster_nodes(),
            "mongo": self.check_mongo_status(),
            "reports": reports,
        }

    def update_report_status(self, report_id: int, new_status: str) -> dict:
        with self._pg_db.transaction() as cur:
            cur.execute(
                """
                UPDATE reporte
                SET estado = %s
                WHERE id_reporte = %s
                RETURNING id_reporte, estado
                """,
                (new_status, report_id),
            )
            row = cur.fetchone()
            if row is None:
                raise NotFoundError("Reporte no encontrado")
            return dict(row)
