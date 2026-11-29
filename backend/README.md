# API de Usus

Servicio REST en Python y FastAPI. `GET /health` permite comprobar que el proceso acepta peticiones HTTP. Se puede ejecutar de forma independiente del cliente Flutter y de las bases de datos.

## Preparar el entorno

Necesitas Python 3.12 con el módulo `venv` y pip. En Ubuntu o Linux Mint, el paquete `python3-venv` proporciona el soporte para crear el entorno con pip. Desde la raíz del repositorio, en Linux o macOS, ejecuta

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -e '.[dev]'
```

En PowerShell, entra en `backend` con `cd backend`, crea el entorno con `py -3.12 -m venv .venv`, actívalo con `.\.venv\Scripts\Activate.ps1` y ejecuta los mismos comandos de instalación con `python`.

## Iniciar y comprobar la API

Desde `backend/`, con el entorno activo, inicia el servidor de desarrollo

```bash
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --reload
```

Desde otra terminal, comprueba el código HTTP y el cuerpo de la respuesta

```bash
curl -i http://127.0.0.1:8000/health
```

La respuesta esperada es HTTP `200 OK`, con tipo `application/json` y cuerpo `{"status":"ok"}`. Puedes consultar y probar la ruta en [Swagger UI](http://127.0.0.1:8000/docs) o descargar el [esquema OpenAPI](http://127.0.0.1:8000/openapi.json).

## Ejecutar las verificaciones

Desde `backend/`, con el entorno activo, ejecuta

```bash
python -m pytest
ruff check app tests
bandit -r app
pip-audit --local --skip-editable
```

pytest verifica el contrato HTTP y exige al menos un 60 % de cobertura del paquete `app`. GitHub Actions ejecuta estos controles en cada push y pull request. La auditoría consulta avisos de vulnerabilidades publicados para las dependencias instaladas.

## Organización

`app/main.py` ensambla la aplicación. `app/api/health.py` define la ruta de estado y su esquema de respuesta. `tests/test_health.py` la consulta mediante el cliente de pruebas HTTP. El contrato previsto para las rutas de catálogo bajo `/api/v1` se describe en el [README del proyecto](../README.md).
