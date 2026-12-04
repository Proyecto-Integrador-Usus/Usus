# Red y HTTPS de la evaluación

## Puertos, NAT y orígenes

El clúster usa dos nodos en Windows y uno en Mint. Los archivos Compose declaran puertos publicados del host al contenedor. Los saltos HTTPS de la tabla se observaron en `tailscale serve status` el 4 de diciembre. Falta confirmar las ACL efectivas de Tailscale y las reglas de Windows.

| Destino | TCP | NAT o escucha | Origen previsto | Evidencia |
| --- | --- | --- | --- | --- |
| Windows, web | `443 → 127.0.0.1:8088` | Proxy TLS de Tailscale Serve | Mint y evaluadores autorizados de la tailnet | Chrome en Mint recibió el documento con `200`. |
| Windows, API | `8443 → 127.0.0.1:8000` | Proxy TLS de Tailscale Serve. En la sesión observada, Python escuchaba en `0.0.0.0:8000`, según `Get-NetTCPConnection`. | Los mismos orígenes de red para HTTPS. Origen CORS configurado para la web en `443`. | Preflight y catálogo con `200` en Chrome. Falta verificar el alcance directo de TCP `8000` en el firewall de Windows. |
| Windows, etcd | `2379/2380`, `2381/2382` | Docker publica los dos pares de cliente/peer | Nodos del clúster por Tailscale | [Compose Windows](../../database/cluster/docker-compose.juan.yml). Verificar política Windows. |
| Windows, PostgreSQL y Patroni | `5432/5433`, `8008/8009` | Docker publica los puertos de los dos nodos | Replicación, API y administración autorizadas | [Compose Windows](../../database/cluster/docker-compose.juan.yml). Verificar política Windows. |
| Mint, etcd, PostgreSQL y Patroni | `2379/2380`, `5432`, `8008` | Docker publica al host. El filtro prioritario de prerouting descarta conexiones LAN a esos puertos. | Juan y procesos del clúster por las rutas previstas | [Compose Mint](../../database/cluster/docker-compose.omar.yml) y [regla LAN](firewall-mint/usus-lan.nft). |
| Mint, SSH | `22` | OpenSSH en el host. El filtro LAN cubre TCP 22. | Juan por Tailscale | [Prueba de llave y contraseña](ssh-linux-mint.md). |
| MongoDB de desarrollo | `27017` | Publicación declarada por el Compose de desarrollo | Aplicación del entorno de desarrollo | [Compose de desarrollo](../../database/docker-compose.yml). Confirmar si ese servicio participa en la evaluación. |

El router y la consola de Tailscale quedan pendientes de inspección. El recorrido propuesto usa Tailscale Serve y loopback en Windows. No requiere una redirección entrante en el router. Los puertos Docker corresponden a la red del host y las reglas ACL de Tailscale gobiernan el tráfico entre miembros de la tailnet.

## Publicación HTTPS en Windows

Usar el FQDN que muestra `tailscale status` para Windows, sin el punto DNS final. La configuración requiere MagicDNS y certificados HTTPS habilitados en la tailnet. Revisar `tailscale serve status` antes de asociar los puertos para verificar si tienen un servicio previo. [Documentación de Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve).

En la terminal de FastAPI, desde `backend/`, usar el intérprete de su entorno virtual y conservar el `.env`. Si FastAPI ya usa `8000`, detenerlo desde su propia terminal antes de arrancar esta configuración. PowerShell agrega la marca de tiempo al registro de acceso saneado.

```powershell
$DnsUsus = 'desktop-cj3f0lt.tail94b38b.ts.net'
$env:CORS_ORIGINS = "https://$DnsUsus"
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --no-access-log 2>&1 |
  ForEach-Object { '{0} {1}' -f (Get-Date -Format o), $_ }
```

En otra terminal, desde la raíz del repo, compilar Flutter y servir el resultado en loopback. Si el entorno virtual de FastAPI tiene otra ruta, usar su intérprete en el paso anterior.

```powershell
$DnsUsus = 'desktop-cj3f0lt.tail94b38b.ts.net'
flutter build web --release --no-wasm-dry-run --no-web-resources-cdn "--dart-define=API_BASE_URL=https://${DnsUsus}:8443/api/v1"
.\backend\.venv\Scripts\python.exe -m http.server 8088 --bind 127.0.0.1 --directory build/web
```

Desde una terminal con permisos para configurar Serve:

```powershell
tailscale serve status
tailscale serve --bg --https=443 http://127.0.0.1:8088
tailscale serve --bg --https=8443 http://127.0.0.1:8000
tailscale serve status
```

Desde Mint, abrir el FQDN de Windows en Chrome. En DevTools, pestaña Network, habilitar **Disable cache**, recargar y guardar el estado `200` de `GET /api/v1/products`, su URL HTTPS y el identificador de un artículo sintético. Confirmar en el navegador el certificado válido. Para CORS, comprobar que la respuesta a la solicitud del catálogo devuelve `Access-Control-Allow-Origin` con el origen exacto del sitio. El cliente Flutter puede mostrar artículos de caché o demostración cuando falla la API. La petición de red y el registro de FastAPI distinguen esos casos.

## Roles de la API

| Identidad o rol | Acceso en FastAPI |
| --- | --- |
| Visitante | Lectura del catálogo y fotos públicas, registro e inicio de sesión. Resumen y gráficas de analítica también se sirven sin JWT en el código actual. |
| Cuenta autenticada | Perfil y teléfono propios, artículos propios, creación y consulta de rentas y operaciones sujetas a propiedad y estado. |
| `arrendador` y `administrador` | Creación y edición de artículos y cambios de estado de renta según la ruta. La edición de artículos conserva la comprobación de propiedad del repositorio. |
| Analítica `POST /sync` | Requiere una cuenta autenticada. La ruta actual no exige el rol `administrador`. |

Véanse los módulos [catálogo](../../backend/app/api/v1/products.py), [rentas](../../backend/app/api/v1/rentals.py), [operaciones](../../backend/app/api/v1/operations.py) y [analítica](../../backend/app/api/v1/analytics.py).
