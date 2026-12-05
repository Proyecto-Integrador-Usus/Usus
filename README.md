# Usus

USUS permite publicar y rentar artículos en Aguascalientes. Flutter consulta FastAPI para autenticación, catálogo, rentas, pagos, envíos, reseñas y reportes. PostgreSQL guarda las operaciones y MongoDB los resultados de analítica. La [bitácora de integración](BITACORA_IA.md#reproducir-la-verificación) contiene los comandos para preparar la base, arrancar el servicio y verificar las aplicaciones.

## Lineamientos considerados

- La referencia visual compartida define la paleta: mostaza `#D4AF37`, marfil `#F5F0E6`, café oscuro `#3B2F2F`, arena `#B08D57` y blanco `#FFFFFF`.
- La portada muestra búsqueda, acceso de invitado, filtros, categorías y tarjetas de artículos.
- Cualquier usuario con sesión iniciada (cliente/arrendador) ve el carrito, favoritos, edición de perfil (`PATCH /api/v1/auth/me`), cupones (`USUS50` / `/coupons/me`), chatbot de soporte (`/support/chat`) y publicación de artículos con mapa interactivo (Leaflet/OpenStreetMap + Google Maps) y asignación automática de zona (`Norte`, `Centro`, `Sur`).
- El rol `administrador` cuenta con panel exclusivo de monitoreo global: totales del sistema, estado de nodos Patroni y MongoDB, gestión de reportes y gráficas globales (`ingresos_por_zona.png`, `rentas_por_categoria.png`, `distribucion_estados.png`).
- La interfaz se adapta a teléfono, tableta y escritorio (Web, Windows y Android APK).

Para el servicio Python, los lineamientos del Proyecto Integrador y la revisión de Usus establecen una estructura por módulos, pruebas con cobertura mínima del 60 % y verificaciones de estilo, seguridad y dependencias. El uso de herramientas de IA se documenta en la [bitácora del proyecto](BITACORA_IA.md).

La evaluación del apartado IV.d se registra en el [reporte de los siete criterios de Seguridad](docs/seguridad/reporte-iv-d.md), con la [matriz CIA + IA](documentation/ANALISIS_RIESGOS.md) y las [decisiones de Seguridad](documentation/DECISIONES_DISENO.md).

## Componentes

- `lib/` contiene la app Flutter. El catálogo y el historial de la cuenta conservan una copia local para consulta. Confirmar una renta requiere conexión con la API.
- `backend/` contiene FastAPI, los repositorios SQL y los servicios de analítica, cifrado y firma.
- `database/` contiene el esquema, las migraciones, los datos sintéticos y la configuración de Docker y Patroni.
- `test/` y `backend/tests/` contienen las pruebas de Flutter y Python.

## Ejecutar

Con PostgreSQL, MongoDB y FastAPI en ejecución, desde la raíz del repositorio:

```bash
flutter pub get
flutter run -d linux --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
```

Para probar en navegador, cambiar `-d linux` por `-d chrome --web-port=8080`. La API debe ser accesible desde el dispositivo que ejecuta Flutter.

Para compilar instaladores apuntando a un endpoint HTTPS remoto (por ejemplo Tailscale Funnel):

```powershell
flutter build windows --release --dart-define=API_BASE_URL=https://desktop-cj3f0lt.tail94b38b.ts.net/api/v1
flutter build apk --release --target-platform android-arm64 --dart-define=API_BASE_URL=https://desktop-cj3f0lt.tail94b38b.ts.net/api/v1
```
