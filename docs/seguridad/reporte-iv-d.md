# Reporte de Seguridad del Proyecto Integrador

Verificación del 4 de diciembre de 2026 en Windows (Juan) y Linux Mint (Omar). Los rótulos siguen el orden de los siete criterios del apartado IV.d, pp. 4–5, de los *Lineamientos del Proyecto Integrador*, versión 5. Seguimiento en [issue #61](https://github.com/Proyecto-Integrador-Usus/Usus/issues/61), [PR #62](https://github.com/Proyecto-Integrador-Usus/Usus/pull/62), [issue #42](https://github.com/Proyecto-Integrador-Usus/Usus/issues/42) y [PR #59](https://github.com/Proyecto-Integrador-Usus/Usus/pull/59).

| Criterio | Evidencia identificable | Estado |
| --- | --- | --- |
| 1. Análisis de riesgos CIA e IA | [Matriz CIA + IA](../../documentation/ANALISIS_RIESGOS.md), con el caso de pérdida de conectividad de etcd y su verificación. | Documentado. |
| 2. Comunicaciones seguras con HTTPS, SSH por llave y VPN | [Chrome en Mint con catálogo HTTP 200](evidencias/chrome-mint-catalogo-https.png), [publicación HTTPS](red-y-https.md#publicación-https-en-windows) y [SSH con llave y rechazo por contraseña sobre Tailscale](ssh-linux-mint.md). | Chrome cargó la web y la consulta del catálogo. SSH y VPN verificados. |
| 3. Arquitectura protegida, firewall, NAT, ACL y roles de API | [Firewall, Tailscale y routers](red-y-https.md#verificación-de-firewall-tailscale-y-routers), [política restringida y prueba posterior](red-y-https.md#verificación-de-mínimo-privilegio), [roles de FastAPI](red-y-https.md#roles-de-la-api) y [verificación anónima 401](#arranque-y-salud). | Tailscale limita las conexiones a los puertos de Usus entre los dos equipos. El clúster, HTTPS y SSH con llave conservaron su funcionamiento. |
| 4. Bitácoras de red y de accesos | [Captura de TLS y acceso FastAPI correlacionados](evidencias/tls-fastapi-2026-12-04.md) y [prueba de saneamiento del log](../../backend/tests/test_crypto_and_access.py). | Verificado con una consulta HTTPS etiquetada y `200` en FastAPI. |
| 5. Criptografía de datos y respaldos | [Bitácora de Argon2id, Fernet y Ed25519](../../BITACORA_IA.md#1-de-diciembre-de-2026--rentas-móviles-y-controles-de-seguridad), [prueba de respaldo modificado](../../backend/tests/test_crypto_and_access.py). | Evidencia histórica y prueba en código. |
| 6. Endurecimiento Linux, detección de intrusos y análisis de tráfico | [SSH por llave](ssh-linux-mint.md), [filtro persistente LAN](firewall-mint/README.md), [prueba de Fail2ban](../../BITACORA_IA.md#3-de-diciembre-de-2026--fail2ban-en-mint) y [captura TLS analizada](#correlación-de-tls-y-fastapi). | Endurecimiento observado, documentación de Fail2ban integrada en `main` mediante el PR #59 y negociación TLS identificada en `tailscale0`. |
| 7. Evaluación autorizada con herramienta de descubrimiento o análisis | [Ficha LAN de Patroni TCP 8008](#evaluación-de-la-exposición-lan) y [verificación con Nmap de la API de Windows](#evaluación-del-acceso-directo-a-fastapi). | Hallazgos y correcciones documentados. Desde Mint, Nmap observó `443/8443` abiertos y `8000` filtrado después de la corrección. |

## Arranque y salud

La recopilación inicial en Mint usó como base `d85752f`. El artículo de referencia, **ID `3`, Bocina Amplificada, zona Centro**, se verificó posteriormente en Chrome desde Mint y en PowerShell desde Windows, consultando el mismo catálogo por HTTPS. En una consulta posterior a la prueba original, la copia de Juan estaba en `main` con `HEAD` en `663d1f9` y cambios locales en dos archivos de analítica. El commit del proceso que atendió la prueba original queda sin confirmar. Horas en Ciudad de México (`UTC−06:00`).

| Hora | Comprobación | Resultado |
| --- | --- | --- |
| 14:31 | Tailscale en Mint y arranque de servicios | Mint conectado. Windows figuró fuera de línea. FastAPI y Patroni local devolvieron `000`, y etcd3 y Patroni estaban detenidos en Mint. |
| 14:38 | `etcdctl endpoint health` desde `usus-etcd3` | Propuesta confirmada en `100.67.223.36:2379`, `100.79.198.101:2379` y `100.79.198.101:2381`. Cada propuesta tardó entre 66 y 70 ms. |
| 14:38 | `GET /cluster` de Patroni desde Mint | `n3-sur` líder y `running`. `n1-norte` réplica síncrona en `streaming`. `n2-centro` réplica en `streaming`. Ambas con `lag=0`. |
| 14:38 | HTTPS en Windows `443` y `8443` | Ambos intentos agotaron el tiempo antes de recibir respuesta HTTP. |
| 14:39 | Mint → API Windows por Tailscale | `GET /api/v1/products?limit=1` obtuvo `200` en `100.79.198.101:8000`. `GET /api/v1/auth/me` sin credenciales obtuvo `401`. |
| 14:39 | `GET /health` en Patroni desde Mint | `200` en `127.0.0.1:8008`. |
| 15:07 | Windows, `GET /` local y `tailscale serve status` | Servidor Flutter en `127.0.0.1:8088` devuelve `200`. Serve publica `443 → 8088` y `8443 → 8000` dentro de la tailnet. |
| 15:09 | Chrome en Mint desde el FQDN HTTPS de Windows | Documento, preflight y petición `products` con `200`. Flutter muestra siete artículos. [Captura](evidencias/chrome-mint-catalogo-https.png). |
| 15:28 | Mint → `http://100.79.198.101:8000/health` | `status: ok`. La escucha observada en `0.0.0.0:8000` admite HTTP directo desde Mint. |
| 15:30 | Verificación posterior desde Mint | HTTP directo en TCP `8000` agotó la conexión. La web en `443` y el catálogo en `8443` devolvieron `200` con validación TLS satisfactoria (`ssl_verify_result=0`). |
| 16:49:42 | Chrome en Mint → `GET /api/v1/products` en Windows por HTTPS `8443` | `200 OK`, artículo `3` en zona `Centro`. `Access-Control-Allow-Origin` devolvió `https://desktop-cj3f0lt.tail94b38b.ts.net`, el mismo origen enviado por Chrome. |
| Posterior a las 16:49 | Windows, `Invoke-RestMethod` al mismo catálogo HTTPS | La respuesta incluyó el artículo `3`, Bocina Amplificada, zona `Centro`. |

En el ensayo del 3 de diciembre UFW quedó inactivo al finalizar. El filtro posterior basado en nftables se instaló mediante `usus-filtro-lan.service` y quedó habilitado al arranque. La lectura del 4 de diciembre a las 14:38 mostró `usus-filtro-lan` activo y habilitado, `nftables.service` inactivo y deshabilitado, UFW activo y habilitado y Fail2ban activo y habilitado. El servicio `usus-filtro-lan` ejecuta `nft -f /etc/usus/usus-lan.nft` por su cuenta. El estado de UFW se registra con fecha para reflejar ambos resultados. [Bitácora del ensayo](../../BITACORA_IA.md#3-de-diciembre-de-2026--prueba-temporal-del-firewall-en-mint).

## Correlación de TLS y FastAPI

| Campo | Registro |
| --- | --- |
| Alcance | Chrome en Mint cargó el catálogo a las 15:09. Para correlacionar red y servidor, Omar realizó una consulta HTTPS controlada desde Mint al mismo endpoint con una marca sintética. |
| Red | `tailscale0`, flujo `100.67.223.36:57014 → 100.79.198.101:8443`. `SYN` a las `15:24:55.069868`, TLS `ClientHello` a las `15:24:55.093084` y `ServerHello` a las `15:24:55.169915` (`UTC−06:00`). |
| Aplicación | FastAPI registró `GET /api/v1/products` con `200`. El registro estándar de Uvicorn contiene `evidencia=mint-20261204T212455Z`. |
| Correspondencia | La marca corresponde a una sola solicitud enviada a las `21:24:55 UTC`, dentro de la captura. El registro de Uvicorn aporta ruta y estado; la captura aporta la hora, los extremos y los mensajes de negociación TLS. |
| Resultado | [Extracto de red y log](evidencias/tls-fastapi-2026-12-04.md). Los dos registros corresponden a la consulta etiquetada. |

Desde una terminal con permisos de captura en Mint, iniciar `tcpdump` justo antes de recargar Chrome. Mantener el archivo bruto local y publicar solo un extracto saneado. El filtro cubre el flujo entre los dos equipos por el puerto de API previsto.

```bash
umask 077
captura_dir=$(mktemp -d)
sudo timeout --signal=INT 30 tcpdump -i tailscale0 -p -nn -s 0 -Z "$(id -un)" \
  -w "$captura_dir/usus-catalogo-tls.pcap" \
  'host 100.67.223.36 and host 100.79.198.101 and tcp port 8443'
tcpdump -nn -tttt -r "$captura_dir/usus-catalogo-tls.pcap"
```

## Evaluación de la exposición LAN

| Campo | Evidencia |
| --- | --- |
| Alcance | Exclusivamente Patroni de Omar, TCP 8008 y ruta `/health`, desde un iPhone del equipo en el Wi-Fi local. SSH, etcd y PostgreSQL quedan fuera de esta prueba desde iPhone. |
| Herramienta y fecha | Safari en iPhone 11 Pro Max, con contraste del contador de nftables en Mint, el 3 de diciembre de 2026. Omar confirmó el cierre de la prueba del filtro el 4 de diciembre. |
| Hallazgo | Antes del filtro, Safari recibió el JSON de salud. Al finalizar la prueba temporal y retirar la regla, la misma consulta volvió a responder desde el mismo Wi-Fi. |
| Corrección | Tabla `inet usus_lan`, cadena de prerouting para las interfaces físicas, con descarte de TCP 8008 y los otros puertos internos de Mint. La aplica `usus-filtro-lan.service`. |
| Resultado posterior | Con el filtro activo, Safari se quedó esperando. En el ensayo del servicio permanente, el contador agregado pasó de 0 a 17 paquetes y 1088 bytes. Después se comprobó el servicio activo y habilitado y se confirmó SSH por Tailscale. El 4 de diciembre se observó el servicio activo y habilitado y Patroni respondió `200` desde loopback. |
| Fuente | [Bitácora del ensayo](../../BITACORA_IA.md#3-de-diciembre-de-2026--prueba-temporal-del-firewall-en-mint), [configuración persistente](firewall-mint/README.md) e [issue #56](https://github.com/Proyecto-Integrador-Usus/Usus/issues/56). |

## Evaluación del acceso directo a FastAPI

| Campo | Evidencia |
| --- | --- |
| Alcance | Exclusivamente Windows de Juan (`100.79.198.101`) desde Mint de Omar por Tailscale. Puertos TCP `443`, `8000` y `8443`. |
| Herramienta y fecha | `curl` y Nmap 7.94SVN desde Mint y `Get-NetTCPConnection` desde Windows, el 4 de diciembre de 2026. |
| Hallazgo | Python escuchaba en `0.0.0.0:8000`. A las 15:28, Mint obtuvo `status: ok` en `http://100.79.198.101:8000/health`. El acceso directo permitía llegar a la API sin pasar por el proxy TLS. |
| Corrección | Juan reinició solo Uvicorn con `--host 127.0.0.1 --port 8000`. Tailscale Serve conservó `8443 → 127.0.0.1:8000`. |
| Resultado posterior | A las 15:30, la conexión HTTP directa a `8000` agotó el tiempo. La web HTTPS en `443` y el catálogo HTTPS en `8443` devolvieron `200` y validaron el certificado. A las 15:31 Nmap confirmó los estados de los tres puertos desde Mint. |

Se usó un escaneo de conexión TCP limitado a esos puertos (`nmap -sT -Pn -n --reason --host-timeout 25s -p 443,8000,8443 100.79.198.101`). Extracto de la salida:

```text
Starting Nmap 7.94SVN at 2026-12-04 15:31 CST
Nmap scan report for 100.79.198.101
PORT     STATE    SERVICE   REASON
443/tcp  open     https     syn-ack
8000/tcp filtered http-alt  no-response
8443/tcp open     https-alt syn-ack
Nmap done: 1 IP address (1 host up) scanned in 1.29 seconds
```

`filtered` describe la ausencia de respuesta desde Mint por Tailscale. Las verificaciones HTTP sobre TLS aportan el resultado de aplicación para `443` y `8443`.
