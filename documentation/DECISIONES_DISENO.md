# Registro de decisiones de Seguridad

| Fecha | Decisión | Motivo y verificación |
| --- | --- | --- |
| 3 dic 2026 | Conservar el filtro LAN específico de Mint y el acceso administrativo por Tailscale. | El iPhone alcanzó Patroni por Wi-Fi antes del filtro. Durante el ensayo, Safari quedó esperando. Con el filtro definitivo activo, Juan abrió una conexión SSH nueva por Tailscale. [Bitácora](../BITACORA_IA.md#3-de-diciembre-de-2026--prueba-temporal-del-firewall-en-mint) |
| 3 dic 2026 | Probar reglas de firewall con retirada programada y verificar desde el contenedor afectado. | El ensayo de UFW reprodujo el bloqueo `etcd3 → host TCP 2379`. La excepción estrecha recuperó las tres comprobaciones desde `etcd3`. [Matriz CIA + IA](ANALISIS_RIESGOS.md) |
| 4 dic 2026 | Conservar la topología existente de dos miembros en Windows y uno en Mint. | etcd requiere dos de tres votos. La caída del equipo Windows deja a Mint sin quórum aunque sus procesos estén activos. Usar el nodo vigente y comprobar el estado antes de tratar PostgreSQL como disponible. [Configuración de clúster](../database/README.md#4-clúster-distribuido-de-3-nodos-patroni--etcd--tls) |
| 4 dic 2026 | Preparar la evaluación con Tailscale Serve y el FQDN de Windows, en puertos HTTPS separados para web y API. | Permite reutilizar los servidores locales y limitar CORS al origen web. La validación se hará desde Chrome en Mint. [Procedimiento](../docs/seguridad/red-y-https.md#publicación-https-en-windows) |
| 4 dic 2026 | Cerrar la comprobación funcional del filtro LAN con la evidencia anterior y la confirmación de Omar. | La prueba del 3 de diciembre registró el comportamiento antes, durante y después del ensayo. La lectura actual verificó el servicio persistente habilitado y Patroni respondió localmente. [Ficha](../docs/seguridad/reporte-iv-d.md#evaluación-de-la-exposición-lan) |

El alcance de este registro es Seguridad. El [issue #42](https://github.com/Proyecto-Integrador-Usus/Usus/issues/42) también solicita documentar CAP/PACELC, fragmentación y MongoDB.
