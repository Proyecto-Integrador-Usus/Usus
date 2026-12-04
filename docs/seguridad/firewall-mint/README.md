# Filtro LAN de Omar

El servicio conserva el filtro ensayado en Wi-Fi y Ethernet para los puertos TCP 22, 2379, 2380, 5432 y 8008. Administra únicamente la tabla `inet usus_lan`. UFW y la excepción de etcd ligada al puente Docker actual se administran por separado. Revisar los nombres de interfaces si cambia el hardware.

## Preparar desde la raíz del repositorio

```bash
sudo nft -c -f docs/seguridad/firewall-mint/usus-lan.nft &&
sudo install -D -m 0644 docs/seguridad/firewall-mint/usus-lan.nft /etc/usus/usus-lan.nft &&
sudo install -m 0644 docs/seguridad/firewall-mint/usus-filtro-lan.service /etc/systemd/system/usus-filtro-lan.service &&
sudo systemctl daemon-reload
```

## Probar desde la terminal local de Mint

Programar la retirada antes del arranque de prueba. Mantener el servicio deshabilitado al arranque durante este ensayo.

```bash
sudo systemd-run --unit="usus-retirar-servicio-$(date +%s)" --on-active=5min /usr/bin/systemctl stop usus-filtro-lan.service &&
sudo systemctl start usus-filtro-lan.service &&
sudo nft list table inet usus_lan
```

Comprobar desde el iPhone que el puerto 8008 queda bloqueado. Abrir una sesión SSH nueva desde Windows por Tailscale. Desde Mint consultar la salud de etcd, el estado de Patroni y el catálogo. Después de cinco minutos comprobar que el servicio está inactivo y la tabla desapareció. Con el ensayo aprobado y el temporizador ya vencido, activar al arranque:

```bash
sudo systemctl enable --now usus-filtro-lan.service &&
systemctl is-enabled usus-filtro-lan.service &&
sudo nft list table inet usus_lan
```

Para revertir desde Mint:

```bash
sudo systemctl disable --now usus-filtro-lan.service
```

Después de un reinicio planificado, verificar el servicio, la tabla, SSH y el clúster. Una interfaz física nueva requiere actualizar el filtro.
