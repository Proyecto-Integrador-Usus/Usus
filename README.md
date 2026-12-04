# Usus

USUS permite publicar y rentar artículos en Aguascalientes. Flutter consulta FastAPI para autenticación, catálogo, rentas, pagos, envíos, reseñas y reportes. PostgreSQL guarda las operaciones y MongoDB los resultados de analítica. La [bitácora de integración](BITACORA_IA.md#reproducir-la-verificación) contiene los comandos para preparar la base, arrancar el servicio y verificar las aplicaciones.

## Lineamientos considerados

- La referencia visual compartida define la paleta: mostaza `#D4AF37`, marfil `#F5F0E6`, café oscuro `#3B2F2F`, arena `#B08D57` y blanco `#FFFFFF`.
- La portada muestra búsqueda, acceso de invitado, filtros, categorías y tarjetas de artículos.
- Cualquier usuario con sesión iniciada ve el carrito y la acción para publicar artículos.
- La interfaz se adapta a teléfono, tableta y escritorio.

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
