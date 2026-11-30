# Base de Datos y Clúster Distribuido - USUS

## 1. Entorno de desarrollo (PostgreSQL 16 + MongoDB 8)

```bash
cd database
cp .env.example .env
docker compose --env-file .env up -d
docker compose ps
```

Verificar tablas, particiones, funciones y seeds en PostgreSQL:

```bash
docker exec -it usus-postgres-dev psql -U postgres -d usus_db -c "\dt+"
docker exec -it usus-postgres-dev psql -U postgres -d usus_db -c "SELECT * FROM directorio_fragmentos;"
docker exec -it usus-postgres-dev psql -U postgres -d usus_db -c "SELECT * FROM v_usuario_enmascarado;"
```

## 2. Cargar ~100,000 registros sintéticos (pandas + psycopg)

```bash
cd database/scripts
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python seed_100k.py
```

## 3. Respaldo y restauración (`pg_dump` / `pg_restore`)

```bash
mkdir -p database/backups
docker exec usus-postgres-dev pg_dump -U postgres -Fc usus_db > database/backups/usus_backup.dump
```

## 4. Clúster distribuido de 3 nodos (Patroni + etcd + TLS)

Generar certificados TLS:

```bash
cd database/cluster
chmod +x gen_certs.sh
./gen_certs.sh
```

### Prueba local (3 nodos en una sola PC):
```bash
docker compose -f docker-compose.cluster-local.yml up -d --build
curl -s http://localhost:8008/cluster | python3 -m json.tool
```

Cargar esquema en el líder actual:
```bash
docker exec -i usus-pg-n2-centro psql -U postgres -c "CREATE DATABASE usus_db;"
docker exec -i usus-pg-n2-centro psql -U postgres -d usus_db < ../01_schema.sql
```

### Demo distribuida 2 + 1 (WireGuard `10.10.0.1` y `10.10.0.2`):
- **PC Juan (`10.10.0.1`):** `docker compose -f docker-compose.juan.yml up -d --build`
- **PC Omar (`10.10.0.2`):** `docker compose -f docker-compose.omar.yml up -d --build`

## Fotos de artículos

La API guarda los archivos seleccionados y el artículo en una misma transacción
de PostgreSQL. La galería conserva las URLs externas y el orden seleccionado.
Las imágenes subidas se sirven desde `/api/v1/product-images/{hash}`. Cada
cliente debe configurar `API_BASE_URL` con la dirección de la API accesible
desde ese dispositivo.

Las instalaciones nuevas crean la tabla con el esquema inicial. Para actualizar
un volumen de desarrollo existente, desde la raíz del repositorio ejecuta:

```bash
docker exec -i usus-postgres-dev psql -v ON_ERROR_STOP=1 -U postgres -d usus_db < database/migrations/003_product_images.sql
```

En el clúster aplica el mismo SQL en el primario vigente. Las rutas locales de
publicaciones anteriores requieren volver a seleccionar la foto original.
