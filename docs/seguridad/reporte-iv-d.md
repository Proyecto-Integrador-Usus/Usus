# Reporte de Seguridad del Proyecto Integrador

Verificación del 4 de diciembre de 2026 en Windows (Juan) y Linux Mint (Omar). Los rótulos resumen los siete criterios de trabajo del apartado IV.d, pp. 4–5. Seguimiento en [issue #61](https://github.com/Proyecto-Integrador-Usus/Usus/issues/61), [issue #42](https://github.com/Proyecto-Integrador-Usus/Usus/issues/42) y [PR #59](https://github.com/Proyecto-Integrador-Usus/Usus/pull/59).

| Criterio | Evidencia identificable | Estado |
| --- | --- | --- |
| 1. Análisis de riesgos CIA e IA | [Matriz CIA + IA](../../documentation/ANALISIS_RIESGOS.md), con el caso de pérdida de conectividad de etcd y su verificación. | Documentado. |
| 2. Red, NAT, VPN y firewall | [Puertos, NAT y orígenes](red-y-https.md#puertos-nat-y-orígenes), [SSH por Tailscale](ssh-linux-mint.md) y [arranque del clúster](#arranque-y-salud). | Mint verificado. Queda por adjuntar la política efectiva de Windows, tailnet y router. |
| 3. Autenticación, roles y mitigación de fuerza bruta | [SSH con llave y rechazo por contraseña](ssh-linux-mint.md), [roles de FastAPI](red-y-https.md#roles-de-la-api), [verificación anónima 401](#arranque-y-salud) y [Fail2ban](https://github.com/Proyecto-Integrador-Usus/Usus/pull/59). | Evidencias disponibles. Revisión de Fail2ban pendiente. |
| 4. Criptografía de datos y respaldos | [Bitácora de Argon2id, Fernet y Ed25519](../../BITACORA_IA.md#1-de-diciembre-de-2026--rentas-móviles-y-controles-de-seguridad), [prueba de respaldo modificado](../../backend/tests/test_crypto_and_access.py). | Evidencia histórica y prueba en código. |
| 5. HTTPS de la web y la API | [Procedimiento por FQDN](red-y-https.md#publicación-https-en-windows) y diagnóstico de los puertos en [arranque y salud](#arranque-y-salud). | Pendiente de evidencia del certificado y catálogo en Chrome. |
| 6. Captura de red y registro de accesos | [Ficha de correlación TLS/FastAPI](#correlación-de-tls-y-fastapi) y [prueba de log saneado](../../backend/tests/test_crypto_and_access.py). | Pendiente de captura y registro correlacionados en vivo. |
| 7. Evaluación autorizada, hallazgo y corrección | [Ficha LAN de Patroni TCP 8008](#evaluación-de-la-exposición-lan). | Comprobación funcional cerrada con Safari. Sin resultado de Nmap o ZAP en el repositorio. |

## Arranque y salud

Base del código en Mint para esta revisión `d85752f`. El artículo de referencia es el **ID 3, zona Centro**, obtenido de FastAPI desde Mint. La coincidencia del ID en Chrome y el commit de Windows siguen pendientes. Horas en Ciudad de México (`UTC−06:00`).

| Hora | Comprobación | Resultado |
| --- | --- | --- |
| 14:31 | Tailscale en Mint y arranque de servicios | Mint conectado. Windows figuró fuera de línea. FastAPI y Patroni local devolvieron `000`, y etcd3 y Patroni estaban detenidos en Mint. |
| 14:38 | `etcdctl endpoint health` desde `usus-etcd3` | Propuesta confirmada en `100.67.223.36:2379`, `100.79.198.101:2379` y `100.79.198.101:2381`. Cada propuesta tardó entre 66 y 70 ms. |
| 14:38 | `GET /cluster` de Patroni desde Mint | `n3-sur` líder y `running`. `n1-norte` réplica síncrona en `streaming`. `n2-centro` réplica en `streaming`. Ambas con `lag=0`. |
| 14:38 | HTTPS en Windows `443` y `8443` | Ambos intentos agotaron el tiempo antes de recibir respuesta HTTP. |
| 14:39 | Mint → API Windows por Tailscale | `GET /api/v1/products?limit=1` obtuvo `200` en `100.79.198.101:8000`. `GET /api/v1/auth/me` sin credenciales obtuvo `401`. |
| 14:39 | `GET /health` en Patroni desde Mint | `200` en `127.0.0.1:8008`. |

En el ensayo del 3 de diciembre UFW quedó inactivo al finalizar. El filtro posterior basado en nftables se instaló mediante `usus-filtro-lan.service` y quedó habilitado al arranque. La lectura del 4 de diciembre a las 14:38 mostró `usus-filtro-lan` activo y habilitado, `nftables.service` inactivo y deshabilitado, UFW activo y habilitado y Fail2ban activo y habilitado. El servicio `usus-filtro-lan` ejecuta `nft -f /etc/usus/usus-lan.nft` por su cuenta. El estado de UFW se registra con fecha para reflejar ambos resultados. [Bitácora del ensayo](../../BITACORA_IA.md#3-de-diciembre-de-2026--prueba-temporal-del-firewall-en-mint).

## Correlación de TLS y FastAPI

| Campo | Registro |
| --- | --- |
| Alcance | Una recarga de Chrome en Mint a la web de Windows en Tailscale, con datos sintéticos. |
| Red | `tailscale0`, origen Mint `100.67.223.36`, destino Windows `100.79.198.101`, TCP `8443` previsto para la API. Guardar el puerto efímero, la hora con zona y los paquetes TLS de esa conexión. |
| Aplicación | Guardar la línea fechada `acceso metodo=GET ruta=/api/v1/products estado=200` emitida por FastAPI y el `200` en Network de Chrome. |
| Correspondencia | Una sola recarga dentro de la ventana. Vincular inicio del flujo, operación de Chrome y registro HTTP por hora. En la interfaz se observa TLS y el log de aplicación aporta método, ruta y estado. |
| Resultado actual | Existe una consulta HTTP `200` por Tailscale. A las 14:41 `tcpdump` identificó `tailscale0` pero la apertura del socket de captura devolvió `Operation not permitted`. Falta la captura con permisos locales y su correlación con el acceso HTTPS. |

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
