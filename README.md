# Usus

Plataforma multiplataforma y distribuida para publicar, cotizar, rentar y dar seguimiento a artículos en Aguascalientes (mobiliario para eventos, herramientas, construcción, jardinería, plomería y audio/video). Proyecto Integrador de 7° semestre (Ingeniería en Sistemas Computacionales · Plan 2023, UAA) desarrollado por **Juan Daniel Arriaga Vera** y **Omar Romero López**.

---

## Arquitectura general

1. **Aplicación cliente multiplataforma (`lib/`) — Flutter / Dart**:
   - Una sola base de código compilable para **Android (APK)**, **Windows (ejecutable nativo `.exe`)** y **Web**.
   - Interfaz Material Design responsiva con la paleta institucional (`#D4AF37` mostaza, `#F5F0E6` marfil, `#3B2F2F` café oscuro, `#B08D57` arena, `#FFFFFF` blanco).
   - Flujo completo para clientes y arrendadores: búsqueda/filtros, publicación con cámara/galería (`image_picker`), mapas interactivos (Leaflet/OpenStreetMap + Google Maps) con detección automática de zona (`Norte`, `Centro`, `Sur`), carrito con calendario inclusivo, cupones (`USUS50`), checkout, seguimiento de envíos/devoluciones, reseñas, reportes, chatbot de ayuda y edición de perfil.
   - Panel exclusivo para `administrador`: métricas globales, monitoreo en vivo de nodos Patroni y MongoDB, gestión de reportes y generación/descarga de gráficas y reportes (`JSON`/`CSV`).
   - Persistencia local *offline-first* (`sqflite` en móvil y `SharedPreferences` en Web/Desktop).

2. **API REST y Analítica (`backend/`) — Python / FastAPI**:
   - Organización modular (`api/`, `core/`, `db/`, `repositories/`, `schemas/`, `services/`).
   - Autenticación JWT con hash **Argon2id**, control de acceso por roles, cifrado simétrico **Fernet** para teléfonos y firma **Ed25519** para respaldos `pg_dump`.
   - Conexión transaccional DB-API 2.0 (`psycopg`) hacia PostgreSQL y cliente `pymongo` hacia MongoDB.
   - Pipeline de limpieza y analítica con `pandas` y generación de gráficas con `Matplotlib` (`ingresos_por_zona.png`, `rentas_por_categoria.png`, `distribucion_estados.png`).
   - Servicio de rutas y geocodificación (`RoutingService`) para ubicación de artículos y entregas.

3. **Almacenamiento distribuido (`database/`) — PostgreSQL 16 (Patroni + etcd) y MongoDB 8**:
   - Fragmentación horizontal por zona (`Norte`, `Centro`, `Sur`) y fragmentación vertical (`usuario_publico` / `usuario_privado`) con `directorio_fragmentos`.
   - Clúster primario-secundario de 3 nodos (`n1-norte`, `n2-centro`, `n3-sur`) con replicación síncrona y conmutación automática (*failover*).
   - Generador sintético de **110,000 registros** (`database/scripts/seed_100k.py`).
   - MongoDB para snapshots de analítica y seguimiento de cupones.

4. **Seguridad e Infraestructura (`docs/seguridad/`, `documentation/`)**:
   - Comunicaciones HTTPS/TLS, túnel VPN con Tailscale y ACL de mínimo privilegio, SSH únicamente con llaves, firewalls (`Windows Firewall`, `UFW`/`nftables`), `Fail2ban`, `tcpdump` y pruebas con `nmap`.
   - Integración continua en `.github/workflows/` (`ruff`, `bandit`, `pytest` ≥ 60 % cobertura, `pip-audit`, `flutter analyze`, `flutter test`).

---

## Estructura del repositorio

- `lib/`: código fuente Flutter/Dart.
- `test/`: pruebas unitarias y de widgets de Flutter.
- `backend/`: API REST FastAPI, servicios Python, scripts (`create_admin.py`) y pruebas `pytest`.
- `database/`: esquema SQL (`01_schema.sql`), migraciones, configuración Docker/Patroni (`cluster/`) y generador `seed_100k.py`.
- `docs/seguridad/`: reporte IV.d y evidencias de red, TLS, firewall y pruebas.
- `documentation/`: matriz de riesgos (`ANALISIS_RIESGOS.md`) y decisiones (`DECISIONES_DISENO.md`).
- `BITACORA_IA.md`: registro transparente del uso de IA conforme al apartado V de los lineamientos.

---

## Requisitos e instalación

- **Python 3.13+** (con entorno virtual `backend/.venv`)
- **Flutter SDK 3.x** (con soporte Web, Windows Desktop y Android SDK para APK)
- **Docker y Docker Compose** (PostgreSQL 16 / Patroni / etcd / MongoDB 8)
- Variables de entorno configuradas fuera del repositorio en `backend/.env` y `database/cluster/.env` (nunca subir secretos o llaves privadas a Git).

### 1. Base de datos distribuida y datos iniciales

```powershell
# Levantar nodos de desarrollo / clúster y MongoDB
cd database\cluster
docker compose --env-file .env -f docker-compose.juan.yml up -d
docker start usus-mongo-dev

# Cargar 110,000 registros sintéticos y crear cuenta administrador (desde backend/)
cd ..\..\backend
.\.venv\Scripts\python.exe -m pip install -e ".[dev]"
.\.venv\Scripts\python.exe ..\database\scripts\seed_100k.py --dsn "postgresql://..."
.\.venv\Scripts\python.exe -m scripts.create_admin
```

### 2. Backend FastAPI y pruebas Python

```powershell
cd backend
.\.venv\Scripts\ruff.exe check app tests scripts
.\.venv\Scripts\bandit.exe -r app
.\.venv\Scripts\pytest.exe
.\.venv\Scripts\pip-audit.exe --local --skip-editable

# Iniciar servidor API (documentación OpenAPI en http://127.0.0.1:8000/docs)
.\.venv\Scripts\uvicorn.exe app.main:app --host 127.0.0.1 --port 8000 --no-access-log
```

### 3. Aplicación Flutter (Web, Windows y Android APK)

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub -j 1

# Ejecutar en desarrollo local
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1

# Compilar entregables release apuntando al servidor HTTPS/API
flutter build web --release --dart-define=API_BASE_URL=https://desktop-cj3f0lt.tail94b38b.ts.net:8443/api/v1
flutter build windows --release --dart-define=API_BASE_URL=https://desktop-cj3f0lt.tail94b38b.ts.net:8443/api/v1
flutter build apk --release --target-platform android-arm64 --dart-define=API_BASE_URL=https://desktop-cj3f0lt.tail94b38b.ts.net:8443/api/v1
```

---

## Documentación complementaria

- [Bitácora de uso de IA](BITACORA_IA.md)
- [Reporte de Seguridad (criterios IV.d)](docs/seguridad/reporte-iv-d.md)
- [Análisis de riesgos (CIA + IA)](documentation/ANALISIS_RIESGOS.md)
- [Registro de decisiones de diseño](documentation/DECISIONES_DISENO.md)
