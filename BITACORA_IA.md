# Bitácora de uso de IA

## 28 de noviembre de 2026 · Base del backend

| Campo | Registro |
| --- | --- |
| Integrante | BrutalDeath9 (usuario Git del entorno de desarrollo). |
| Herramienta | OpenAI Codex. |
| Propósito | Implementar la base del servicio Python y verificar el contrato de `GET /health`. |
| Resultado | Se implementó la estructura FastAPI propuesta en el README. La ruta comprueba que el proceso HTTP responde y puede probarse antes de integrar PostgreSQL o el cliente Flutter. Se añadieron instrucciones de ejecución y los controles de calidad previstos en la revisión del proyecto. |
| Verificación local | pytest pasó con 100 % de cobertura del paquete inicial. Uvicorn respondió por HTTP con 200 y el JSON esperado, y publicó la ruta en OpenAPI. Ruff y Bandit pasaron. pip-audit no encontró vulnerabilidades conocidas en las dependencias instaladas. |
| Commit relacionado | `20f527f` · Crea la base del backend de Usus con FastAPI. |

## 29 de noviembre de 2026 · Base de datos PostgreSQL, Docker y clúster distribuido

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera. |
| Herramienta | Antigravity (Gemini). |
| Propósito | Diseñar e implementar el esquema relacional en `database/01_schema.sql`, la configuración Docker de desarrollo (PostgreSQL 16 + MongoDB 8), el clúster distribuido Patroni + etcd (3 nodos, esquema 2 + 1) y el script `seed_100k.py` con `pandas`. |
| Resultado | Se implementaron tablas particionadas por zona (`Norte`, `Centro`, `Sur`), fragmentación vertical de `usuario`, vista enmascarada, `directorio_fragmentos`, 6 funciones SQL, 7 triggers, roles de mínimo privilegio y generación/carga de 110,000 registros sintéticos. |
| Verificación local | Contenedores `usus-postgres-dev` y `usus-mongo-dev` levantados en estado `healthy`; carga exitosa de 5,003 usuarios, 10,005 artículos, 45,001 rentas, 35,001 pagos, 15,001 reseñas y 45,001 registros en `auditoria_renta`; respaldo `pg_dump` de 1.6 MB generado correctamente. |
| Commit relacionado | Pendiente de registrar en PR de `feature/database-docker-schema`. |

## 29 de noviembre de 2026 · Backend FastAPI, PostgreSQL (psycopg), MongoDB y Analítica

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera. |
| Herramienta | Antigravity (Gemini). |
| Propósito | Implementar la API REST en `backend/` con FastAPI, DB-API 2.0 (`psycopg`) con transacciones explícitas, `pymongo`, autenticación JWT con Argon2id por roles, pipeline OLAP con `pandas` y 3 gráficas `matplotlib`. |
| Resultado | Se implementaron `app/core/` (configuración `.env`, excepciones de dominio, seguridad JWT/Argon2), `app/db/`, `app/repositories/`, endpoints `/api/v1/*` compatibles con Flutter (`RestCatalogRepository`), servicio de analítica OLAP y pruebas unitarias/integración. |
| Verificación local | `ruff check app tests` sin errores; `pytest` con 5 pruebas pasando y 72.37% de cobertura; `bandit -r app` con 0 hallazgos; `pip-audit` sin vulnerabilidades conocidas. |
| Commit relacionado | Pendiente de registrar en PR de `feature/backend-api-postgres-mongo`. |

## 29 de noviembre de 2026 · Integración Flutter (HTTP, sqflite y recurso nativo)

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera. |
| Herramienta | Antigravity (Gemini). |
| Propósito | Conectar Flutter a FastAPI (`http`), implementar persistencia local multiplataforma (`sqflite` en móvil y `SharedPreferences` en Web/Desktop) e integrar cámara/galería (`image_picker`) en `PublishProductPage`. |
| Resultado | Se crearon `ApiClient`, `LocalCatalogStore`, `OfflineFirstCatalogRepository`, `RestAuthRepository`, permisos en `AndroidManifest.xml` y botones de cámara/galería con manejo de errores en plataformas sin cámara. |
| Verificación local | Pendiente de correr `flutter pub get`, `flutter analyze` y `flutter test` en entorno con Flutter SDK (Windows). |
| Commit relacionado | Pendiente de registrar en PR de `feature/flutter-api-localdb-native`. |

## 1 de diciembre de 2026 · Procedimientos almacenados y validación del clúster Patroni

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera. |
| Herramienta | Antigravity (Gemini). |
| Propósito | Agregar procedimientos almacenados (`sp_registrar_renta_completa`, `sp_finalizar_renta`) en `database/01_schema.sql` y `database/migrations/006_stored_procedures.sql`, y validar el clúster distribuido de 3 nodos (Patroni + etcd + TLS) en Docker. |
| Resultado | Se implementaron ambos procedimientos almacenados y se corrigió la copia de certificados TLS en `database/cluster/Dockerfile` y `entrypoint.sh` usando `gosu`. |
| Verificación local | `CALL sp_registrar_renta_completa` y `CALL sp_finalizar_renta` ejecutados con éxito en `usus-postgres-dev`. En `docker-compose.cluster-local.yml` se verificó replicación síncrona (`lag: 0`), caída de `n2-centro`, promoción automática de `n1-norte` a `leader` (`timeline: 2`), `n3-sur` como `sync_standby` y reincorporación automática de `n2-centro` como `replica` en `streaming`. |
| Commit relacionado | Pendiente de registrar en PR de `feature/db-procedure-and-cluster-test`. |
