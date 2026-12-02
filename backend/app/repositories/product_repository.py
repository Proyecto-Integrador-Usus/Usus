from app.core.exceptions import NotFoundError
from app.db.postgres import PostgresDatabase
from app.schemas.models import ProductCreate, ProductOut
from app.services.product_images import store_photo


class ProductRepository:
    """Repositorio de artículos compatible con RestCatalogRepository de Flutter."""

    def __init__(self, db: PostgresDatabase) -> None:
        self._db = db

    def list_products(
        self,
        category: str | None = None,
        zona: str | None = None,
        search: str | None = None,
        limit: int | None = 50,
        owner_id: int | None = None,
    ) -> list[ProductOut]:
        clauses = ["1=1"]
        params: list[object] = []

        if owner_id is not None:
            clauses.append("a.id_propietario = %s")
            params.append(owner_id)
        else:
            clauses.append("a.disponible")
        clauses.append("a.eliminado_en IS NULL")
        if category and category != "all":
            clauses.append("c.slug = %s")
            params.append(category.lower())
        if zona:
            clauses.append("a.zona = %s")
            params.append(zona)
        if search:
            clauses.append("(a.nombre ILIKE %s OR a.descripcion ILIKE %s)")
            pattern = f"%{search}%"
            params.extend([pattern, pattern])

        params.append(limit)
        where_sql = " AND ".join(clauses)

        query = f"""
            SELECT
                a.id_articulo, a.id_propietario, a.punto_recoleccion,
                a.nombre,
                c.slug AS category,
                a.precio_dia,
                a.ubicacion,
                a.zona,
                fn_promedio_calificacion(a.id_articulo) AS rating,
                a.image_url,
                a.image_urls,
                a.es_popular,
                a.descripcion,
                a.deposito,
                a.estado,
                a.disponible
            FROM articulo a
            JOIN categoria c ON c.id_categoria = a.id_categoria
            WHERE {where_sql}
            ORDER BY a.es_popular DESC, a.id_articulo DESC
            LIMIT %s
        """  # nosec B608 - clauses son estáticos y los valores van parametrizados con %s

        with self._db.transaction() as cur:
            cur.execute(query, tuple(params))
            rows = cur.fetchall()

        return [
            ProductOut(
                id=str(row["id_articulo"]),
                owner_id=row.get("id_propietario"),
                pickup_address=row.get("punto_recoleccion", ""),
                name=row["nombre"],
                category=row["category"],
                price_per_day=float(row["precio_dia"]),
                location=row["ubicacion"],
                zona=row["zona"],
                rating=float(row["rating"] or 0.0),
                image_url=row["image_url"] or "",
                image_urls=list(row["image_urls"] or []),
                is_popular=bool(row["es_popular"]),
                description=row["descripcion"] or "",
                deposit=float(row["deposito"] or 0.0),
                condition=row["estado"],
                is_available=bool(row["disponible"]),
            )
            for row in rows
        ]

    def delete_product(self, owner_id: int, product_id: int) -> None:
        with self._db.transaction() as cur:
            cur.execute(
                "UPDATE articulo SET eliminado_en = CURRENT_TIMESTAMP, "
                "disponible = FALSE WHERE id_articulo = %s AND id_propietario = %s "
                "AND eliminado_en IS NULL",
                (product_id, owner_id),
            )
            if cur.rowcount == 0:
                raise NotFoundError("Publicación no encontrada")

    def get_photo(self, digest: str) -> bytes:
        with self._db.transaction() as cur:
            cur.execute(
                "SELECT contenido FROM articulo_imagen WHERE hash_sha256 = %s",
                (digest,),
            )
            row = cur.fetchone()
        if row is None:
            raise NotFoundError("Foto no encontrada")
        return bytes(row["contenido"])

    def create_product(self, owner_id: int, data: ProductCreate) -> ProductOut:
        return self.save_product(owner_id, data)

    def save_product(
        self, owner_id: int, data: ProductCreate, product_id: int | None = None
    ) -> ProductOut:
        with self._db.transaction() as cur:
            existing = None
            existing_photos = set()
            if product_id is not None:
                cur.execute(
                    "SELECT zona, ubicacion, disponible, es_popular, "
                    "image_url, image_urls, "
                    "fn_promedio_calificacion(id_articulo) AS rating FROM articulo "
                    "WHERE id_articulo = %s AND id_propietario = %s "
                    "AND eliminado_en IS NULL FOR UPDATE",
                    (product_id, owner_id),
                )
                existing = cur.fetchone()
                if existing is None:
                    raise NotFoundError("Publicación no encontrada")
                existing_photos.update(existing["image_urls"] or [])
                existing_photos.add(existing["image_url"])

            cur.execute(
                "SELECT id_categoria, slug FROM categoria WHERE slug = %s",
                (data.category.lower(),),
            )
            cat = cur.fetchone()
            if cat is None:
                raise NotFoundError(f"Categoría no válida: {data.category}")

            sources = data.image_urls or ([data.image_url] if data.image_url else [])
            gallery = [
                src if src in existing_photos else store_photo(cur, src)
                for src in sources
            ]
            if data.image_url and data.image_url not in sources:
                cover = store_photo(cur, data.image_url)
            elif data.image_url:
                cover = gallery[sources.index(data.image_url)]
            else:
                cover = gallery[0] if gallery else ""

            if existing is not None:
                cur.execute(
                    "UPDATE articulo SET nombre=%s, descripcion=%s, precio_dia=%s, "
                    "deposito=%s, id_categoria=%s, estado=%s, "
                    "image_url=%s, image_urls=%s, disponible=%s, punto_recoleccion=%s "
                    "WHERE id_articulo=%s AND zona=%s AND id_propietario=%s",
                    (
                        data.name,
                        data.description,
                        data.price_per_day,
                        data.deposit,
                        cat["id_categoria"],
                        data.condition,
                        cover,
                        gallery,
                        data.is_available,
                        data.pickup_address,
                        product_id,
                        existing["zona"],
                        owner_id,
                    ),
                )
                new_id = product_id
            else:
                cur.execute(
                    """
                    INSERT INTO articulo (
                        id_propietario, id_categoria, zona, ubicacion, nombre,
                        descripcion, precio_dia, deposito, estado, disponible,
                        es_popular, image_url, image_urls, punto_recoleccion
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                    RETURNING id_articulo
                    """,
                    (
                        owner_id,
                        cat["id_categoria"],
                        data.zona,
                        data.location,
                        data.name,
                        data.description,
                        data.price_per_day,
                        data.deposit,
                        data.condition,
                        data.is_available,
                        data.is_popular,
                        cover,
                        gallery,
                        data.pickup_address,
                    ),
                )
                new_id = cur.fetchone()["id_articulo"]

        return ProductOut(
            id=str(new_id),
            owner_id=owner_id,
            pickup_address=data.pickup_address,
            name=data.name,
            category=cat["slug"],
            price_per_day=data.price_per_day,
            location=existing["ubicacion"] if existing else data.location,
            zona=existing["zona"] if existing else data.zona,
            rating=float(existing["rating"] or 0) if existing else 0.0,
            image_url=cover,
            image_urls=gallery,
            is_popular=existing["es_popular"] if existing else data.is_popular,
            description=data.description,
            deposit=data.deposit,
            condition=data.condition,
            is_available=data.is_available,
        )
