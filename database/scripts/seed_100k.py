"""Genera, limpia y carga ~100,000 registros sintéticos de USUS (Aguascalientes) en PostgreSQL."""

from __future__ import annotations

import argparse
import os
import random
from datetime import date, timedelta
from pathlib import Path

import pandas as pd
import psycopg

ZONAS = ["Norte", "Centro", "Sur"]
COLONIAS = {
    "Norte": ["Bosques del Prado Norte", "Trojes de Alonso", "Pocitos", "Pulgas Pandas"],
    "Centro": ["Zona Centro", "Col. Altavista", "Barrio de San Marcos", "Col. Gremial"],
    "Sur": ["Pilar Blanco", "Jardines de la Asunción", "Villas de la Cantera", "Ojo de Agua"],
}
NOMBRES = [
    "Juan", "Omar", "Sofía", "María", "Carlos", "Ana", "Luis", "Fernanda",
    "Diego", "Valeria", "Mateo", "Camila", "Jorge", "Lucía", "Andrés", "Paula",
]
APELLIDOS = [
    "Arriaga", "Romero", "Martínez", "López", "Hernández", "González",
    "Pérez", "Sánchez", "Ramírez", "Torres", "Flores", "Gutiérrez",
]
ARTICULOS_BASE = [
    ("party", "Paquete 10 Sillas Plegables + Tablón", 250.0, 300.0),
    ("party", "Carpa 6x4m Impermeable", 850.0, 1000.0),
    ("party", "Mesa Redonda + 8 Sillas Tiffany", 340.0, 400.0),
    ("audio", "Bocina Amplificada 15 Pulgadas", 420.0, 500.0),
    ("audio", "Kit Proyector HD + Pantalla", 520.0, 800.0),
    ("construction", "Andamio Tubular 2 Cuerpos", 300.0, 700.0),
    ("construction", "Revolvedora 1 Saco", 650.0, 1200.0),
    ("plumbing", "Termofusora Profesional PPR", 220.0, 400.0),
    ("gardening", "Podadora a Gasolina 20 Pulgadas", 380.0, 500.0),
    ("tools", "Rotomartillo Industrial SDS Plus", 310.0, 600.0),
]
METODOS_PAGO = ["tarjeta", "spei", "efectivo", "oxxo"]


def build_datasets(
    n_users: int = 5000,
    n_articles: int = 10000,
    n_rentals: int = 45000,
    seed: int = 42,
) -> dict[str, pd.DataFrame]:
    rng = random.Random(seed)

    # 1. Usuarios (~5,000)
    users_rows = []
    for i in range(1, n_users + 1):
        zona = ZONAS[i % 3]
        nombre = rng.choice(NOMBRES)
        apellido = rng.choice(APELLIDOS)
        rol_id = 2 if i % 5 == 0 else 1  # 20% arrendadores, 80% arrendatarios
        users_rows.append({
            "id_rol": rol_id,
            "nombre": f"  {nombre} ",
            "apellido": f"{apellido} ",
            "zona": zona,
            "correo": f"Usuario.{i}.{nombre.lower()}@usus-ags.mx ",
            "telefono": f"449{1000000 + i}",
            "direccion": f"{rng.choice(COLONIAS[zona])}, Aguascalientes",
            "contrasena_hash": "$argon2id$synthetic$hash_demo",
        })
    df_users = pd.DataFrame(users_rows)
    df_users["nombre"] = df_users["nombre"].str.strip()
    df_users["apellido"] = df_users["apellido"].str.strip()
    df_users["correo"] = df_users["correo"].str.strip().str.lower()
    df_users = df_users.drop_duplicates(subset=["correo"]).reset_index(drop=True)

    # 2. Artículos (~10,000)
    arrendadores_idx = df_users.index[df_users["id_rol"] == 2].tolist()
    articles_rows = []
    for i in range(1, n_articles + 1):
        slug, base_name, base_price, base_dep = rng.choice(ARTICULOS_BASE)
        zona = ZONAS[i % 3]
        articles_rows.append({
            "owner_offset": rng.choice(arrendadores_idx),
            "categoria_slug": slug,
            "zona": zona,
            "ubicacion": f"{rng.choice(COLONIAS[zona])}, Aguascalientes",
            "nombre": f"{base_name} #{i}",
            "descripcion": f"Equipo disponible en {zona} de Aguascalientes.",
            "precio_dia": round(base_price * rng.uniform(0.85, 1.25), 2),
            "deposito": base_dep,
            "estado": rng.choice(["Excelente", "Buen estado", "Como nuevo"]),
            "disponible": True,
            "es_popular": (i % 10 == 0),
        })
    df_articles = pd.DataFrame(articles_rows)
    df_articles = df_articles[df_articles["precio_dia"] > 0].reset_index(drop=True)

    # 3. Rentas (~45,000), Pagos (~35,000), Reseñas (~15,000) -> >100,000 registros totales
    # Para evitar traslapes en trg_renta_disponibilidad, asignamos ventanas disjuntas por artículo.
    base_start = date(2023, 1, 1)
    rentals_rows = []
    payments_rows = []
    reviews_rows = []

    slots_per_article = max(1, (n_rentals // len(df_articles)) + 1)
    idx_rental = 0
    for art_offset in range(len(df_articles)):
        art = df_articles.iloc[art_offset]
        for slot in range(slots_per_article):
            if idx_rental >= n_rentals:
                break
            f_ini = base_start + timedelta(days=slot * 6)
            f_fin = f_ini + timedelta(days=rng.randint(1, 3))
            dias = (f_fin - f_ini).days + 1
            monto = round(float(art["precio_dia"]) * dias, 2)
            estado = "finalizada" if idx_rental % 10 != 0 else "cancelada"
            rentals_rows.append({
                "user_offset": rng.randrange(len(df_users)),
                "art_offset": art_offset,
                "zona": art["zona"],
                "fecha_inicio": f_ini,
                "fecha_fin": f_fin,
                "precio_dia_pactado": float(art["precio_dia"]),
                "monto_total": monto,
                "estado": estado,
            })
            if estado == "finalizada" and len(payments_rows) < 35000:
                payments_rows.append({
                    "rental_offset": idx_rental,
                    "zona": art["zona"],
                    "monto": monto,
                    "metodo_pago": rng.choice(METODOS_PAGO),
                    "estado": "completado",
                })
                if len(reviews_rows) < 15000 and idx_rental % 2 == 0:
                    reviews_rows.append({
                        "rental_offset": idx_rental,
                        "zona": art["zona"],
                        "calificacion": rng.randint(4, 5),
                        "comentario": "Excelente servicio y puntualidad en Aguascalientes.",
                    })
            idx_rental += 1
        if idx_rental >= n_rentals:
            break

    return {
        "usuarios": df_users,
        "articulos": df_articles,
        "rentas": pd.DataFrame(rentals_rows),
        "pagos": pd.DataFrame(payments_rows),
        "resenas": pd.DataFrame(reviews_rows),
    }


def export_csvs(datasets: dict[str, pd.DataFrame], out_dir: Path) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, df in datasets.items():
        df.to_csv(out_dir / f"{name}.csv", index=False)


def load_to_postgres(datasets: dict[str, pd.DataFrame], dsn: str) -> None:
    df_u = datasets["usuarios"]
    df_a = datasets["articulos"]
    df_r = datasets["rentas"]
    df_p = datasets["pagos"]
    df_res = datasets["resenas"]

    with psycopg.connect(dsn) as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT slug, id_categoria FROM categoria;")
            cat_map = dict(cur.fetchall())

            # Insertar usuarios
            user_ids: list[int] = []
            for row in df_u.itertuples(index=False):
                cur.execute(
                    """
                    INSERT INTO usuario_publico (id_rol, nombre, apellido, zona)
                    VALUES (%s, %s, %s, %s)
                    RETURNING id_usuario
                    """,
                    (int(row.id_rol), row.nombre, row.apellido, row.zona),
                )
                uid = cur.fetchone()[0]
                user_ids.append(uid)
                cur.execute(
                    """
                    INSERT INTO usuario_privado (id_usuario, correo, telefono, direccion, contrasena_hash)
                    VALUES (%s, %s, %s, %s, %s)
                    ON CONFLICT (correo) DO NOTHING
                    """,
                    (uid, row.correo, row.telefono, row.direccion, row.contrasena_hash),
                )

            # Insertar artículos
            art_ids: list[tuple[int, str]] = []
            for row in df_a.itertuples(index=False):
                owner_id = user_ids[int(row.owner_offset)]
                cat_id = cat_map[row.categoria_slug]
                cur.execute(
                    """
                    INSERT INTO articulo (
                        id_propietario, id_categoria, zona, ubicacion, nombre,
                        descripcion, precio_dia, deposito, estado, disponible, es_popular
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                    RETURNING id_articulo
                    """,
                    (
                        owner_id, cat_id, row.zona, row.ubicacion, row.nombre,
                        row.descripcion, float(row.precio_dia), float(row.deposito),
                        row.estado, bool(row.disponible), bool(row.es_popular),
                    ),
                )
                art_ids.append((cur.fetchone()[0], row.zona))

            # Insertar rentas
            rental_ids: list[tuple[int, str]] = []
            for row in df_r.itertuples(index=False):
                uid = user_ids[int(row.user_offset)]
                aid, zona = art_ids[int(row.art_offset)]
                cur.execute(
                    """
                    INSERT INTO renta (
                        id_usuario, id_articulo, zona, fecha_inicio, fecha_fin,
                        precio_dia_pactado, monto_total, estado
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                    RETURNING id_renta
                    """,
                    (
                        uid, aid, zona, row.fecha_inicio, row.fecha_fin,
                        float(row.precio_dia_pactado), float(row.monto_total), row.estado,
                    ),
                )
                rental_ids.append((cur.fetchone()[0], zona))

            # Insertar pagos en lotes
            pago_params = [
                (rental_ids[int(r.rental_offset)][0], r.zona, float(r.monto), r.metodo_pago, r.estado)
                for r in df_p.itertuples(index=False)
            ]
            cur.executemany(
                "INSERT INTO pago (id_renta, zona, monto, metodo_pago, estado) VALUES (%s, %s, %s, %s, %s)",
                pago_params,
            )

            # Insertar reseñas en lotes
            resena_params = [
                (rental_ids[int(r.rental_offset)][0], r.zona, int(r.calificacion), r.comentario)
                for r in df_res.itertuples(index=False)
            ]
            cur.executemany(
                "INSERT INTO resena (id_renta, zona, calificacion, comentario) VALUES (%s, %s, %s, %s)",
                resena_params,
            )
        conn.commit()


def main() -> None:
    parser = argparse.ArgumentParser(description="Genera y carga ~100k registros sintéticos para USUS.")
    parser.add_argument(
        "--dsn",
        default=os.getenv(
            "DATABASE_URL",
            "postgresql://postgres:usus_dev_root_pass@localhost:5432/usus_db",
        ),
        help="Cadena de conexión PostgreSQL",
    )
    parser.add_argument("--export-only", action="store_true", help="Solo genera CSVs en database/data/")
    parser.add_argument("--users", type=int, default=5000)
    parser.add_argument("--articles", type=int, default=10000)
    parser.add_argument("--rentals", type=int, default=45000)
    args = parser.parse_args()

    datasets = build_datasets(
        n_users=args.users,
        n_articles=args.articles,
        n_rentals=args.rentals,
    )
    total = sum(len(df) for df in datasets.values())
    print(f"Datasets generados y limpios: {total:,} registros totales.")
    for k, df in datasets.items():
        print(f"  - {k}: {len(df):,}")

    data_dir = Path(__file__).resolve().parent.parent / "data"
    export_csvs(datasets, data_dir)
    print(f"CSVs exportados en {data_dir}")

    if not args.export_only:
        load_to_postgres(datasets, args.dsn)
        print("Carga en PostgreSQL completada con éxito.")


if __name__ == "__main__":
    main()
