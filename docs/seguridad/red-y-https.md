# Red y HTTPS de la evaluación

## Puertos, NAT y orígenes

El clúster usa dos nodos en Windows y uno en Mint. Los archivos Compose declaran puertos publicados del host al contenedor. Los saltos HTTPS de la tabla se observaron en `tailscale serve status` el 4 de diciembre. La [verificación de firewall, Tailscale y routers](#verificación-de-firewall-tailscale-y-routers) distingue los orígenes previstos de los permisos observados.

| Destino | TCP | NAT o escucha | Origen previsto | Evidencia |
| --- | --- | --- | --- | --- |
| Windows, web | `443 → 127.0.0.1:8088` | Proxy TLS de Tailscale Serve | Mint y evaluadores autorizados de la tailnet | Chrome en Mint recibió el documento con `200`. |
| Windows, API | `8443 → 127.0.0.1:8000` | Proxy TLS de Tailscale Serve. Juan limitó Uvicorn a loopback tras detectar la escucha original en `0.0.0.0:8000`. | Los mismos orígenes de red para HTTPS. Origen CORS configurado para la web en `443`. | [Desde Mint, HTTPS `200` tras corregir el acceso directo](reporte-iv-d.md#evaluación-del-acceso-directo-a-fastapi). |
| Windows, etcd | `2379/2380`, `2381/2382` | Docker publica los dos pares de cliente/peer | Nodos del clúster por Tailscale | [Compose Windows](../../database/cluster/docker-compose.juan.yml) y [reglas de Windows](#verificación-de-firewall-tailscale-y-routers). |
| Windows, PostgreSQL y Patroni | `5432/5433`, `8008/8009` | Docker publica los puertos de los dos nodos | Replicación, API y administración autorizadas | [Compose Windows](../../database/cluster/docker-compose.juan.yml) y [reglas de Windows](#verificación-de-firewall-tailscale-y-routers). |
| Mint, etcd, PostgreSQL y Patroni | `2379/2380`, `5432`, `8008` | Docker publica al host. El filtro prioritario de prerouting descarta conexiones LAN a esos puertos. | Juan y procesos del clúster por las rutas previstas | [Compose Mint](../../database/cluster/docker-compose.omar.yml) y [regla LAN](firewall-mint/usus-lan.nft). |
| Mint, SSH | `22` | OpenSSH en el host. El filtro LAN cubre TCP 22. | Juan por Tailscale | [Prueba de llave y contraseña](ssh-linux-mint.md). |
| MongoDB de desarrollo | `27017` | Publicación declarada por el Compose de desarrollo | Aplicación del entorno de desarrollo | [Compose de desarrollo](../../database/docker-compose.yml). Confirmar si ese servicio participa en la evaluación. |

## Verificación de firewall, Tailscale y routers

Lecturas del 4 de diciembre de 2026. Juan y Omar operaron en redes locales distintas.

| Componente | Política observada | Fuente |
| --- | --- | --- |
| Perfiles de Windows | `Domain`, `Private` y `Public`: `Enabled=True`, acción entrante predeterminada `Block`. | `Get-NetFirewallProfile -PolicyStore ActiveStore` en Windows. |
| Docker Desktop y Python en Windows | Reglas `Allow` por programa para `com.docker.backend.exe` y `python.exe`, perfiles `Private` y `Public`, puerto y origen `Any`. | Reglas de entrada habilitadas y filtros de aplicación, puerto y dirección en `ActiveStore`. |
| Tailscale en Windows | `Tailscale USUS Cluster` permite entrada por la interfaz `Tailscale` en todos los perfiles. `Tailscale-Process` permite UDP para `tailscaled.exe`. Las dos reglas `Tailscale-In`, en `Domain` y `Private`, están acotadas a las direcciones locales Tailscale IPv4 e IPv6 de Juan. | Filtros de interfaz, dirección, protocolo y aplicación en `ActiveStore`. |
| Regla explícita TCP `8443` | La entrada `ms-resource:AppTitle` está asociada a `Spotify.exe`. La publicación de Usus se comprobó mediante Tailscale Serve y la solicitud HTTPS desde Mint. | Filtro de aplicación de la regla y [prueba de HTTPS](reporte-iv-d.md#evaluación-del-acceso-directo-a-fastapi). |
| Política inicial de la tailnet | `src=["*"]`, `dst=["*"]`, `ip=["*"]`. La regla permitía todos los puertos y protocolos entre los miembros. Se reemplazó por los dos grants de la comprobación posterior. | Vista **General access rules** de la consola de Tailscale. |
| Router de Omar | Router Huawei HG8145V5 en `192.168.100.1`. La tabla **IPv4 Port Mapping** estaba vacía. | Consulta directa del panel y puerta de enlace identificada con `ip route show default`. |
| Router de Juan | En una red separada, Juan confirmó que la tabla de redirecciones de puertos estaba vacía. | Verificación comunicada por el equipo. |

La inspección de los routers cubre las tablas de redirecciones IPv4. La prueba desde Mint confirmó HTTPS en `443` y `8443` y el filtrado de `8000` después de limitar Uvicorn a loopback.

### Verificación de mínimo privilegio

Para la entrega, los integrantes confirmaron que solo deben acceder los equipos de Juan y Omar. A las `18:11` la vista publicada **General access rules** de Tailscale mostró solo estos dos grants, cada uno limitado a las direcciones IPv4 e IPv6 de los dos equipos:

| Origen → destino | TCP | Uso |
| --- | --- | --- |
| Mint → Windows | `443`, `8443`, `2379–2382`, `5432–5433`, `8008–8009` | Web, API y comunicación con los dos nodos que residen en Windows. |
| Windows → Mint | `22`, `2379–2380`, `5432`, `8008` | Administración SSH y comunicación con el nodo que reside en Mint. |

Comprobación posterior del 4 de diciembre de 2026 a las `18:12` (`UTC−06:00`) desde Mint:

| Comprobación | Resultado |
| --- | --- |
| `etcdctl endpoint health` desde `usus-etcd3` | Los endpoints `100.79.198.101:2379`, `100.79.198.101:2381` y `100.67.223.36:2379` confirmaron la propuesta. |
| Patroni `GET /cluster` desde Mint | `n3-sur` líder `running`. `n1-norte` réplica síncrona y `n2-centro` réplica, ambas en `streaming` con `lag=0`. |
| Web HTTPS `443` y catálogo HTTPS `8443` | HTTP `200` y certificado validado (`ssl_verify_result=0`) para ambos. |
| HTTP directo a Windows TCP `8000` | Agotó el tiempo de conexión (`HTTP 000` en curl). |
| SSH de Windows a Mint TCP `22` | A las `18:14:46`, `whoami` devolvió `brutaldeath`. `sshd` registró `Accepted publickey` desde `100.79.198.101` con llave Ed25519. |

El intento inicial de SSH de Juan con `BatchMode=yes` alcanzó el servidor en Mint y recibió `Permission denied (publickey)` a las `18:11:14`. Juan abrió después una nueva conexión interactiva con la misma llave y se autenticó. El registro original de rechazo por contraseña se conserva en la [prueba de SSH](ssh-linux-mint.md#resultado-del-3-de-diciembre-de-2026).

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
