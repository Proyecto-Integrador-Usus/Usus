# Usus

Aplicación Flutter para encontrar y rentar artículos por categoría y ubicación. El cliente Flutter usa datos de demostración. El backend en Python y FastAPI expone `GET /health` y su documentación OpenAPI. Las instrucciones para instalar, ejecutar y probar el servicio están en la [guía del backend](backend/README.md).

## Lineamientos considerados

- La referencia visual compartida define la paleta: mostaza `#D4AF37`, marfil `#F5F0E6`, café oscuro `#3B2F2F`, arena `#B08D57` y blanco `#FFFFFF`.
- La portada muestra búsqueda, acceso de invitado, filtros, categorías y tarjetas de artículos.
- Cualquier usuario con sesión iniciada ve el carrito y la acción para publicar artículos.
- La interfaz se adapta a teléfono, tableta y escritorio.

Para el servicio Python, los lineamientos del Proyecto Integrador y la revisión de Usus establecen una estructura por módulos, pruebas con cobertura mínima del 60 % y verificaciones de estilo, seguridad y dependencias. El uso de herramientas de IA se documenta en la [bitácora del proyecto](BITACORA_IA.md).

## Estructura actual del front

```text
lib/
├── core/
│   └── theme/                 # Paleta y tema compartido
├── features/
│   ├── auth/                 # Pantallas de acceso y repositorio de cuentas demo
│   └── catalog/
│       ├── data/              # Repositorio de catálogo y datos demo
│       ├── domain/            # Producto y categorías
│       └── presentation/      # Portada, filtros y tarjetas
└── main.dart                 # Arranque y composición de dependencias
```

El contrato `CatalogRepository` permite cambiar `DemoCatalogRepository` por un adaptador REST sin acoplar las pantallas. La sesión y el carrito de esta portada son solo de demostración y se reinician al cerrar la app.

## Registro y acceso

Para probar el flujo, selecciona **Crear cuenta**, registra tus datos de ejemplo, incluida la dirección. Después de cerrar sesión puedes entrar con el mismo correo y contraseña mientras la app siga en ejecución.

La cuenta reúne nombre, apellido, dirección y correo único. La dirección corresponde a `USUARIO.direccion` en el modelo previsto. La demo conserva estos datos en memoria mientras la app está abierta.

## Estructura recomendada al integrar Python y base de datos

Mantener el servidor como proyecto independiente del cliente Flutter facilita instalar dependencias, ejecutar despliegues y configurar ambientes por separado:

```text
usus/
├── lib/                       # App Flutter (front)
├── backend/                   # API Python (recomendación: FastAPI)
│   ├── app/
│   │   ├── api/v1/            # Rutas HTTP y esquemas de entrada/salida
│   │   ├── core/              # Configuración, seguridad y manejo de errores
│   │   ├── models/            # Modelos ORM
│   │   ├── repositories/      # Consultas y persistencia
│   │   ├── services/          # Reglas de negocio
│   │   └── main.py            # Ensamble de la API
│   ├── migrations/            # Migraciones versionadas
│   ├── tests/
│   └── pyproject.toml
├── database/
│   ├── migrations/            # Única fuente de migraciones (si se prefiere centralizarla)
│   ├── seeds/                 # Datos iniciales de desarrollo
│   └── README.md              # Motor, respaldos y diagrama de datos
└── README.md
```

Para evitar duplicar migraciones, elijan **una sola** ubicación: `backend/migrations/` o `database/migrations/`. Para este proyecto recomiendo `backend/migrations/`, junto al ORM. En producción, las credenciales deben venir de variables de entorno y nunca guardarse en Flutter ni en el repositorio.

### Contrato inicial sugerido para el catálogo

- `GET /api/v1/products?category=&search=&min_price=&max_price=&location=` devuelve `{"items": [...]}`.
- Cada artículo expone `id`, `name`, `category`, `price_per_day`, `location`, `rating` e `image_url`.
- El front configura la URL base al crear una implementación de `CatalogRepository`; el catálogo de esta portada actualmente usa datos demo locales.
- `RestCatalogRepository` ya adapta la respuesta JSON al modelo del front y recibe un transporte HTTP inyectado. La URL base se prepara con `CatalogApiConfig` y `--dart-define=API_BASE_URL=...`; al elegir cliente HTTP se inyectará su función GET en el repositorio.
- Autenticación, publicación, carrito y pagos requieren endpoints propios y validación del lado del servidor antes de usarse con datos reales.

## Ejecutar

```bash
flutter pub get
flutter run
```
