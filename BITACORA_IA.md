# Bitácora de uso de IA

## 24–27 de noviembre de 2026 · Base multiplataforma, diseño Material y flujos en Flutter

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera y Omar Romero López. |
| Herramienta | Antigravity (Gemini) y GitHub Copilot / OpenAI Codex. |
| Propósito | Construir la aplicación base en Flutter/Dart desde una sola base de código con interfaz Material Design responsiva (teléfono, tableta y escritorio), paleta visual de Usus (`#D4AF37`, `#F5F0E6`, `#3B2F2F`, `#B08D57`), navegación multipantalla, validaciones de formularios, catálogo, carrito, checkout y perfil. |
| Resultado | Se estructuraron `lib/core/` (`theme`, `validation`, `storage`), `lib/features/auth/`, `lib/features/catalog/`, `lib/features/cart/`, `lib/features/rentals/` y `lib/features/profile/`, con widgets `Stateful`, controladores desacoplados, repositorios intercambiables y pruebas de widgets iniciales (`test/widget_test.dart`, `test/profile_test.dart`, `test/product_details_test.dart`). |
| Verificación local | `flutter analyze --no-pub` sin observaciones y pruebas de widgets aprobadas en resoluciones móvil (`390x844`) y escritorio (`1280x900`). |
| Commit relacionado | Commits iniciales previos a la integración del backend (`24–27 de noviembre de 2026`). |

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

## 1 de diciembre de 2026 · Rentas móviles y controles de seguridad

Trabajo local en Linux Mint con OpenAI Codex. [Issue #41](https://github.com/Proyecto-Integrador-Usus/Usus/issues/41), rama `feature/rentas-moviles-seguridad`, basada en `main` después del PR #40.

Flutter envía el carrito a `POST /api/v1/rentals/checkout`. PostgreSQL calcula el importe, reserva cada artículo por periodo y guarda sus pagos y envíos en una sola transacción. El envío a domicilio se cobra una vez por carrito. Cada línea tiene un folio de renta para el seguimiento, la reseña y los reportes. Un reintento del mismo checkout conserva los folios. La pantalla recupera el historial, pagos y envíos de la cuenta desde la API y guarda la última lectura para consultarla sin conexión. Una escritura necesita confirmación de FastAPI. El registro de un pago en este proyecto es de demostración y no ejecuta cargos bancarios.

La API cifra los teléfonos de las cuentas nuevas con Fernet. Guarda el número cifrado en `usuario_privado.telefono_cifrado` y los cuatro últimos dígitos en `telefono`. La cuenta autenticada puede recuperar su teléfono en `GET /api/v1/auth/me/phone`. Por decisión del equipo se conservan los teléfonos anteriores. La clave está en el entorno local del backend. Se necesita la misma clave para abrir los datos de un respaldo. El registro de accesos usa método, plantilla de ruta, resultado HTTP y eventos de autenticación denegada.

### Resultados locales

| Verificación | Resultado |
| --- | --- |
| Flutter | Análisis sin observaciones y 15 pruebas aprobadas. La prueba del repositorio cubre reintento tras un corte, lectura de la caché al recrear el repositorio y separación entre cuentas. |
| FastAPI y PostgreSQL 16 | 16 pruebas aprobadas, cobertura de 82.37 %. Se comprobó cifrado y lectura del teléfono propio, rollback por total incorrecto, dos periodos con un único cargo de envío, reintentos de checkout y reporte, permisos de pago y envío, recepción, devolución y reseña. La prueba revierte sus registros al terminar. |
| Controles de código y dependencias | Ruff pasó. Bandit terminó sin hallazgos y pip-audit sin vulnerabilidades conocidas en el entorno instalado. |
| Respaldos | Firma Ed25519 verificada sobre un pg_dump del esquema local. Una prueba adicional modificó el archivo después de firmarlo y comprobó que la verificación fallaba. |
| Linux y Chrome | Ambas compilaciones release arrancaron y solicitaron el catálogo a FastAPI con HTTP 200. La prueba de Chrome usó el origen autorizado `http://localhost:8080`. |
| Instalación limpia | El esquema completo se instaló en un PostgreSQL 16 Alpine vacío y el rol de la aplicación pudo leer la tabla de checkout. Se aplicaron las migraciones 003 a 007 en la base local. |
| Android | APK y dispositivo físico pendientes por decisión del equipo. |

### Reproducir la verificación

Ejecutar desde la raíz del repositorio. Para un volumen existente, las migraciones se aplican juntas. Conservar el archivo `backend/.env` de la instalación.

```bash
docker compose -f database/docker-compose.yml up -d
cat database/migrations/00{3,4,5,6,7}*.sql | docker exec -i usus-postgres-dev psql -X -1 -v ON_ERROR_STOP=1 -U postgres -d usus_db
cd backend
.venv/bin/python -m pip install -e '.[dev]'
.venv/bin/python -m app.services.phone_crypto init
.venv/bin/ruff check app tests
USUS_TEST_POSTGRES=1 .venv/bin/python -m pytest
.venv/bin/bandit -r app
.venv/bin/pip-audit --local --skip-editable
.venv/bin/python -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --no-access-log
```

Desde otra terminal, en la raíz, comprobar la API y los clientes. El servidor web sirve el resultado compilado en `http://localhost:8080`. Al abrir ese sitio en Chrome y al ejecutar el binario Linux debe aparecer en FastAPI un acceso `GET /api/v1/products` con estado 200.

```bash
curl -fsS http://127.0.0.1:8000/health
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
CMAKE_BUILD_PARALLEL_LEVEL=2 flutter build linux --no-pub
./build/linux/x64/release/bundle/usus
flutter build web --no-pub --no-wasm-dry-run --optimization-level=2 --no-web-resources-cdn
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

Cerrar la ventana Linux para continuar con la compilación web. Con el servidor web activo, abrir Chrome desde una tercera terminal.

```bash
google-chrome http://localhost:8080
```

Para demostrar la firma, ejecutar desde `backend/` y conservar la clave pública de confianza. El ejemplo usa un directorio privado nuevo y un dump del esquema.

```bash
umask 077
firma_dir=$(mktemp -d)
docker exec usus-postgres-dev pg_dump -U postgres -Fc --schema-only usus_db > "$firma_dir/esquema.dump"
.venv/bin/python -m app.services.backup_signature keygen "$firma_dir/privada" "$firma_dir/publica"
.venv/bin/python -m app.services.backup_signature sign "$firma_dir/privada" "$firma_dir/esquema.dump" "$firma_dir/esquema.sig"
.venv/bin/python -m app.services.backup_signature verify "$firma_dir/publica" "$firma_dir/esquema.dump" "$firma_dir/esquema.sig"
```

Android queda pendiente por acuerdo con el equipo. Cuando estén instalados el JDK y el Android SDK y haya un dispositivo autorizado, ejecutar desde la raíz con FastAPI escuchando en el puerto 8000.

```bash
flutter doctor -v
adb devices -l
adb reverse tcp:8000 tcp:8000
flutter build apk --release --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

En el teléfono, publicar una foto de cámara y otra de galería, probar denegar y conceder el permiso, confirmar una renta y volver a abrir la aplicación sin red para comprobar la lectura de SQLite.

## 1 de diciembre de 2026 · Panel "Mis artículos rentados" y flujo de devolución

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera. |
| Herramienta | Antigravity (Gemini). |
| Propósito | Implementar la vista del arrendador ("Mis artículos rentados") y los estados intermedios de logística y devolución (`listo_para_recoger`, `devolucion_en_camino`, `devolucion_recibida`) con trazabilidad de fecha y usuario que confirma. |
| Resultado | Se creó `database/migrations/008_owner_rentals_and_return_flow.sql`, se actualizó `database/01_schema.sql`, se añadió `GET /api/v1/rentals/owner` y se extendió `POST /api/v1/shipments/{id}/status` en FastAPI; en Flutter se añadió `OwnerRentalSummary`, el flujo en `RentalsController`/`RestRentalsRepository` y las secciones "Artículos que renté" y "Mis artículos rentados" en `ProfilePage`. |
| Verificación local | `ruff check app tests` sin errores; `pytest` con 16 pruebas pasando (1 omitida de Postgres) y 69.48% de cobertura; `bandit -r app` con 0 hallazgos. |
| Commit relacionado | Pendiente de registrar en PR de `feature/owner-rentals-and-return-flow`. |

## 2 de diciembre de 2026 · Validaciones y modalidades de entrega

Rama local `feature/validaciones-entrega-rentas`. El propietario elige si comparte un punto de recolección al publicar o editar. Las publicaciones anteriores quedan con envío a domicilio hasta que su propietario habilite un punto. El registro conserva el domicilio privado de la cuenta y el inicio de sesión lo recupera para entregas. Las fechas inclusivas se pueden cambiar con el calendario del carrito.

Flutter y FastAPI comprueban la propiedad del artículo. PostgreSQL guarda el punto autorizado de cada publicación al confirmar la recolección. Para envío se usa el domicilio del cliente y este confirma manualmente el nodo Norte, Centro o Sur según lo acordado. El pago es una simulación y la aplicación no solicita datos bancarios.

Migración para otros volúmenes de desarrollo:

```bash
docker exec -i usus-postgres-dev psql -X -1 -v ON_ERROR_STOP=1 -U postgres -d usus_db < database/migrations/009_recoleccion_articulo.sql
```

Seguimiento en [issue #46](https://github.com/Proyecto-Integrador-Usus/Usus/issues/46). Verificación local: análisis Flutter sin observaciones, 15 pruebas Flutter aprobadas, 17 pruebas del backend aprobadas con 83.39% de cobertura, Ruff sin errores y Bandit sin hallazgos. Se aplicó la migración 009 a PostgreSQL local.

## 3 de diciembre de 2026 · Administración remota de Mint

Se abrió el issue #54 y se comprobó el estado inicial de SSH y Tailscale en Mint.
La guía de preparación y verificación está en [SSH de Juan a Mint](docs/seguridad/ssh-linux-mint.md).
Juan comprobó desde Windows el acceso con su llave y el rechazo del intento por contraseña.

## 3 de diciembre de 2026 · Prueba temporal del firewall en Mint

Seguimiento en [issue #56](https://github.com/Proyecto-Integrador-Usus/Usus/issues/56). Se aplicó una regla temporal de nftables sobre Wi-Fi y Ethernet para los puertos TCP 22, 2379, 2380, 5432 y 8008. Los tres miembros de etcd respondieron a la comprobación de salud durante la primera ventana. En la repetición, Juan comunicó una conexión SSH nueva por Tailscale que devolvió el usuario y el nombre del equipo esperado. Tras los cinco minutos, Omar comprobó que la tabla temporal ya no existía.

La prueba negativa desde otro dispositivo en la LAN, la configuración permanente y la verificación posterior de la replicación y del catálogo quedan pendientes. UFW estaba inactivo durante la prueba.

Durante una prueba independiente de cinco minutos con UFW activo, Juan abrió una sesión SSH nueva por Tailscale y Omar confirmó inmediatamente después el estado activo de UFW. Patroni informó que n3-sur era líder y que ambas réplicas estaban en streaming con retraso reportado de cero. Desde el contenedor etcd3, la consulta a los dos endpoints de Juan tuvo éxito, pero la solicitud a la dirección Tailscale publicada del propio Omar agotó el tiempo de espera. El mismo miembro respondió por loopback dentro del contenedor y a la consulta HTTP desde Mint. La prueba de SSH pasó; la ruta desde el contenedor a su propio endpoint publicado requiere revisión antes de activar UFW de forma permanente.

A las 18:00:43 el registro de systemd confirmó la desactivación automática de UFW. Al repetir la misma consulta desde etcd3, los tres endpoints respondieron correctamente.

En la siguiente prueba, el registro del kernel permitió identificar la conexión bloqueada desde etcd3 hacia el puerto TCP 2379 del propio host. Omar guardó una excepción de entrada limitada al puente Docker, la IP del contenedor, la dirección de destino y ese puerto. Con UFW activo, los tres miembros confirmaron una propuesta desde etcd3. Durante la misma ventana, Patroni informó que n3-sur estaba operativo como líder, n2-centro como réplica síncrona y n1-norte como réplica, ambas en streaming con retraso reportado de cero. Una consulta desde Mint a la API de Juan por Tailscale devolvió un artículo del catálogo. La regla depende de la dirección y el puente actuales del contenedor.

Desde un iPhone 11 Pro Max conectado al Wi-Fi local, Safari recibió la respuesta JSON de Patroni en `/health` (TCP 8008). Al repetir la consulta con la regla temporal activa, Safari quedó esperando y Mint mostró 34 paquetes descartados (2176 bytes). El contador agrega el tráfico de los cinco puertos de la regla y de ambas interfaces físicas. La comprobación desde el teléfono cubrió el puerto 8008 por Wi-Fi.

Tras los cinco minutos, Omar confirmó que la tabla temporal había desaparecido. Desde el mismo iPhone y por el mismo Wi-Fi, una nueva consulta a `/health` volvió a responder. Patroni informó que n3-sur seguía como líder, con n2-centro en replicación síncrona y n1-norte en replicación asíncrona.

Omar instaló el servicio usus-filtro-lan y lo inició con retirada programada a cinco minutos. Durante el ensayo, Safari quedó esperando al consultar Patroni por Wi-Fi y el contador agregado de la regla pasó de cero a 17 paquetes (1088 bytes). En esa comprobación el servicio estaba activo y su arranque automático seguía deshabilitado.

Tras el ensayo, se verificó que el filtro LAN estaba activo y habilitado para el arranque y que el temporizador de retirada ya no estaba programado. Los tres miembros de etcd respondieron, n3-sur figuraba como líder y ambas réplicas seguían en streaming con retraso reportado de cero. El catálogo de la API de Juan devolvió un artículo al consultarlo desde Mint. La comprobación posterior a un reinicio real queda pendiente.

Con el filtro definitivo activo, Juan abrió una sesión SSH nueva desde PowerShell por Tailscale usando su llave. Los comandos remotos whoami y hostname devolvieron la cuenta y el equipo de Omar esperados.

## 3 de diciembre de 2026 · Fail2ban en Mint

Seguimiento en [issue #58](https://github.com/Proyecto-Integrador-Usus/Usus/issues/58). Fail2ban 1.0.2 estaba activo y habilitado para el arranque. La vigilancia de SSH mostró el filtro del journal para sshd. En una prueba manual, la IP de documentación 192.0.2.123 apareció en la lista de bloqueo y pasó de nuevo a estar ausente tras el desbloqueo. El contador de bloqueos activos pasó de 0 a 1 y regresó a 0; el acumulado permaneció en 1. El contador de fallos de autenticación permaneció en cero durante esta prueba.

La configuración efectiva de sshd indicó maxretry=5, findtime=600 y bantime=600. Omar notificó fallos simulados con fail2ban-client para 192.0.2.124. Después de cuatro, el total de fallos era 4 y la lista de bloqueos estaba vacía. Después del quinto, el total llegó a 5 y la IP apareció en la lista automáticamente. Esta prueba ejercitó el umbral mediante eventos simulados. El registro de Fail2ban mostró Ban a las 22:12:49,832 y Unban a las 22:22:49,452 (599,620 segundos). La consulta posterior mostró cero bloqueos activos, cinco fallos acumulados y dos bloqueos históricos.

## 4 de diciembre de 2026 · Evidencias de los siete criterios de Seguridad

Omar y OpenAI Codex consolidaron las pruebas con base en el commit `d85752f` de `main`. Seguimiento en el [issue #61](https://github.com/Proyecto-Integrador-Usus/Usus/issues/61), rama `feature/evidencias-seguridad-61` y [PR #62](https://github.com/Proyecto-Integrador-Usus/Usus/pull/62). El [reporte IV.d](docs/seguridad/reporte-iv-d.md) vincula cada criterio de los lineamientos con la evidencia disponible. Las decisiones y el riesgo de una regla propuesta por IA están en el [registro de decisiones](documentation/DECISIONES_DISENO.md) y la [matriz CIA + IA](documentation/ANALISIS_RIESGOS.md).

Desde Mint, con ambos equipos conectados, los tres miembros de etcd confirmaron propuestas y Patroni mostró a `n3-sur` como líder, `n1-norte` como réplica síncrona y ambas réplicas en `streaming` con `lag=0`. La API de Windows devolvió `200` para el catálogo, con el artículo ID `3`, y `401` para una solicitud anónima al perfil. Los intentos iniciales de HTTPS a los dos puertos propuestos agotaron el tiempo de conexión. El [procedimiento para Windows](docs/seguridad/red-y-https.md) deja documentados FQDN, origen CORS, rutas y verificación en Chrome.

Omar confirmó cerrada la prueba LAN de Patroni con la evidencia previa del iPhone y el filtro activo. El 4 de diciembre `usus-filtro-lan.service` seguía activo y habilitado y Patroni devolvió `200` desde loopback. El filtro usa nftables mediante el servicio específico. UFW, que terminó inactivo en el ensayo anterior, figuró activo y habilitado en la lectura actual. Se conservó el estado observado con su fecha.

A las 15:07, Juan comprobó `200 OK` del servidor web de Flutter en `127.0.0.1:8088`. El puerto `8080` ya respondía desde otro servidor y la publicación anterior de la web llegó a devolver `502` en Chrome. Juan actualizó Tailscale Serve a `443 → 8088` y conservó `8443 → 8000` para la API. A las 15:09, Omar abrió el FQDN de Windows desde Chrome en Mint y vio siete artículos. DevTools registró `200` para el documento, el preflight y `products`. [Captura de Chrome](docs/seguridad/evidencias/chrome-mint-catalogo-https.png).

A las 15:12, Omar capturó tráfico en `tailscale0` con `tcpdump` e identificó `ClientHello` y `ServerHello` en el puerto `8443`. FastAPI registraba accesos sin hora individual. Para vincular una entrada concreta, a las 15:24:55 Omar repitió la consulta con la marca `mint-20261204T212455Z`. La segunda captura mostró la negociación TLS del flujo `100.67.223.36:57014 → 100.79.198.101:8443`. Juan compartió la línea del servidor con esa misma marca, `GET /api/v1/products` y `200 OK`. [Extracto correlacionado](docs/seguridad/evidencias/tls-fastapi-2026-12-04.md).

En Windows, `Get-NetTCPConnection` mostró que Python escuchaba en `0.0.0.0:8000`. A las 15:28, Mint obtuvo `status: ok` consultando `/health` por HTTP directo sobre Tailscale. Juan limitó Uvicorn a `127.0.0.1:8000`. A las 15:30, desde Mint la conexión directa agotó el tiempo y la web y el catálogo devolvieron `200` por HTTPS con certificado validado. A las 15:31, Nmap verificó desde Mint que `443/8443` seguían abiertos y `8000` estaba filtrado desde ese origen. [Ficha del hallazgo, corrección y salida de Nmap](docs/seguridad/reporte-iv-d.md#evaluación-del-acceso-directo-a-fastapi).

El [PR #59 de Fail2ban](https://github.com/Proyecto-Integrador-Usus/Usus/pull/59) aporta la prueba del quinto fallo simulado y la caducidad del bloqueo.

## 4 de diciembre de 2026 · Firewall, política de Tailscale y NAT

Juan consultó la política efectiva de Windows. Los tres perfiles de firewall estaban habilitados y bloqueaban la entrada por defecto. Las excepciones de Docker Desktop y Python permitían entrada por aplicación en los perfiles privado y público. `Tailscale USUS Cluster` estaba limitada a la interfaz `Tailscale` y las dos reglas `Tailscale-In` a las direcciones locales Tailscale de Windows. La regla de aplicación que mencionaba explícitamente TCP `8443` correspondía a Spotify.

Omar consultó **General access rules** y comprobó que la política de la tailnet permitía todos los puertos y protocolos entre todos sus miembros. La revisión del **IPv4 Port Mapping** del Huawei de Omar mostró una tabla vacía. Juan confirmó lo mismo en el router de su red separada. Se registró el permiso amplio de la tailnet como riesgo residual, y se conservaron los extractos de la política sin datos de cuenta. [Evidencia de firewall, Tailscale y routers](docs/seguridad/red-y-https.md#verificación-de-firewall-tailscale-y-routers), [issue #63](https://github.com/Proyecto-Integrador-Usus/Usus/issues/63).

## 4 de diciembre de 2026 · Comprobación del catálogo desde ambos equipos

A las 16:49:42, hora de Ciudad de México, Chrome en Mint recibió `200 OK` en `GET /api/v1/products` por HTTPS en el puerto `8443`. El encabezado `Access-Control-Allow-Origin` coincidió con el origen HTTPS de la web. Omar identificó el artículo `3`, Bocina Amplificada, zona `Centro`, y Juan recuperó el mismo ID, artículo y zona desde PowerShell contra la misma URL.

La copia de Juan se observó en `main` con `HEAD` en `663d1f9` y cambios de analítica en curso. Esa observación se hizo después de la primera prueba y no identifica la revisión del proceso que la atendió. [Reporte de arranque y salud](docs/seguridad/reporte-iv-d.md#arranque-y-salud), [issue #65](https://github.com/Proyecto-Integrador-Usus/Usus/issues/65).

## 4 de diciembre de 2026 · Mínimo privilegio en Tailscale

Omar reemplazó el permiso general por dos reglas que limitan acceso a los equipos de Omar y Juan y a los puertos de Usus. La consola de Tailscale mostró ambas reglas publicadas a las 18:11. A las 18:12, Mint verificó propuestas confirmadas de los tres miembros de etcd, un líder y dos réplicas de Patroni en `streaming` con `lag=0`, y `200` en la web y el catálogo por HTTPS con certificado válido. El acceso HTTP directo en `8000` siguió sin responder.

El intento SSH desde Windows con `BatchMode=yes` llegó al servidor en Mint y recibió `Permission denied (publickey)`. A las 18:14:46, una nueva conexión interactiva con la misma llave devolvió `brutaldeath` al ejecutar `whoami`. El registro de `sshd` en Mint confirmó `Accepted publickey` desde `100.79.198.101` mediante Ed25519. [Comprobación de mínimo privilegio](docs/seguridad/red-y-https.md#verificación-de-mínimo-privilegio), [issue #67](https://github.com/Proyecto-Integrador-Usus/Usus/issues/67).

## 5 de diciembre de 2026 · Panel de administrador, mapas interactivos, cupones y analítica final

| Campo | Registro |
| --- | --- |
| Integrante | Juan Daniel Arriaga Vera. |
| Herramienta | Antigravity (Gemini). |
| Propósito | Completar el perfil exclusivo de administrador (`administrador`), cargar los 110,000 registros sintéticos en el clúster, integrar mapas interactivos Leaflet/OSM + Google Maps con origen real del artículo, habilitar edición de perfil (`PATCH /api/v1/auth/me`), integrar cupones/chatbot (`USUS50`) y actualizar las gráficas de analítica. |
| Resultado | Se implementaron `backend/app/api/v1/admin.py`, `backend/app/services/admin_service.py` y `backend/scripts/create_admin.py` (`admin@usus.mx`), ocultando las acciones de cliente/arrendador para el rol administrador. Se integró `InteractiveAgsMap` (Web/IO) en `PublishProductPage`, `CheckoutPage` y `ShipmentTrackingPage` con geocodificación vía `POST /api/v1/routing/estimate` y cálculo automático de zona (`Norte`, `Centro`, `Sur`) con coordenadas reales del artículo como punto amarillo de origen. Se corrigió el total enviado en checkout cuando hay cupón activo antes de `/coupons/redeem`. En `AnalyticsService` se incluyeron siempre las 3 zonas aunque estén en `0`, barras multicolor por categoría, 2 gráficas para arrendador (sin tendencia mensual) y 3 gráficas globales para administrador con `distribucion_estados.png`. |
| Verificación local | `seed_100k.py` cargó 110,000 registros en PostgreSQL (5,000 usuarios, 10,000 artículos, 45,000 rentas, 35,000 pagos, 15,000 reseñas). `ruff check app tests scripts` sin errores; `bandit -r app` sin hallazgos; `pytest --no-cov tests\test_analytics.py tests\test_routing.py` con 3 pruebas aprobadas; `flutter analyze --no-pub` sin observaciones y `flutter test --no-pub` con todas las pruebas aprobadas. Compilación release de Windows (`usus.exe`) y APK (`android-arm64`) apuntando por HTTPS vía Tailscale Funnel. |
| Commit relacionado | Rama `feature/aguascalientes-zones-maps-routing`. |
