# Consulta HTTPS del catálogo correlacionada con FastAPI

El 4 de diciembre de 2026, Mint envió una sola consulta del catálogo con la marca sintética `mint-20261204T212455Z`, generada a las `21:24:55 UTC` (`15:24:55` en Ciudad de México). `tcpdump` capturó en `tailscale0` el tráfico entre Mint y el puerto `8443` de Windows durante la solicitud. Este extracto conserva metadatos y deja el archivo bruto en Mint.

| Hora en Ciudad de México | Origen | Destino | Evento |
| --- | --- | --- | --- |
| `15:24:55.069868` | `100.67.223.36:57014` | `100.79.198.101:8443` | TCP SYN |
| `15:24:55.087524` | `100.79.198.101:8443` | `100.67.223.36:57014` | TCP SYN/ACK |
| `15:24:55.093084` | `100.67.223.36:57014` | `100.79.198.101:8443` | TLS ClientHello |
| `15:24:55.169915` | `100.79.198.101:8443` | `100.67.223.36:57014` | TLS ServerHello |

Extracto de FastAPI en Windows:

```text
INFO:     acceso metodo=GET ruta=/api/v1/products estado=200
INFO:     100.67.223.36:0 - "GET /api/v1/products?limit=1&evidencia=mint-20261204T212455Z HTTP/1.1" 200 OK
```

La marca identifica en el registro de FastAPI la consulta enviada en la ventana de captura. La hora proviene de Mint; el formato actual del registro estándar de Uvicorn no incluye hora. El puerto `57014` corresponde al flujo TLS visto desde Mint y `:0` aparece en la dirección reenviada por el proxy. La ruta y el estado HTTP se obtuvieron del servidor de aplicaciones, sin descifrar el tráfico.
