# SSH de Juan a Linux Mint por Tailscale

Seguimiento en [issue #54](https://github.com/Proyecto-Integrador-Usus/Usus/issues/54).

## Estado inicial observado el 3 de diciembre de 2026

En Mint, el usuario local es `brutaldeath`. Tailscale estaba activo con la IP
`100.67.223.36`. OpenSSH Server estaba sin instalar y el puerto 22 no aparecía
en escucha. PostgreSQL (5432), etcd (2379 y 2380) y Patroni (8008) aparecían en
escucha. La consulta del estado de UFW requiere privilegios locales.

## Juan · preparar la llave en PowerShell

```powershell
$key = "$env:USERPROFILE\.ssh\usus_mint"
New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh" | Out-Null
if (!(Test-Path $key) -and !(Test-Path "$key.pub")) { ssh-keygen -t ed25519 -f $key -C "juan-usus" }
ssh-keygen -lf "$key.pub"
Get-Content "$key.pub"
```

Al generar la llave, elegir una frase de paso. Compartir la línea pública
`ssh-ed25519 ...` con Omar y contrastar la huella SHA256 por llamada.

## Omar · preparar el acceso en la terminal local de Mint

Guardar la línea pública recibida en `~/juan-usus.pub` y comparar la huella.
Si coincide, ejecutar lo siguiente desde la cuenta `brutaldeath`.

```bash
ssh-keygen -lf ~/juan-usus.pub
install -d -m 700 ~/.ssh
touch ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
clave="from=\"100.79.198.101\" $(cat ~/juan-usus.pub)"
grep -qxF "$clave" ~/.ssh/authorized_keys || printf '%s\n' "$clave" >> ~/.ssh/authorized_keys
sudo ufw status verbose
```

En esta instalación nueva, preparar la configuración **antes de instalar el
servidor**, porque el paquete puede iniciar el servicio automáticamente.
El acceso administrativo previsto es desde la IP Tailscale de Juan.

```bash
sudo install -d -m 755 /etc/ssh/sshd_config.d
sudoedit /etc/ssh/sshd_config.d/00-usus.conf
```

Contenido del archivo:

```text
PubkeyAuthentication yes
AuthenticationMethods publickey
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
AllowUsers brutaldeath@100.79.198.101
```

```bash
sudo apt update && sudo apt install openssh-server
sudo install -d -o root -g root -m 0755 /run/sshd &&
sudo /usr/sbin/sshd -t && sudo systemctl enable --now ssh
sudo /usr/sbin/sshd -T | grep -E '^(authenticationmethods|passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication|permitrootlogin|allowusers) '
sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

Si UFW ya está activo y bloquea el acceso, permitir únicamente la conexión
desde Juan por la interfaz privada:

```bash
sudo ufw allow in on tailscale0 from 100.79.198.101 to 100.67.223.36 port 22 proto tcp
```

## Juan · verificar y guardar evidencia desde PowerShell

Comparar la huella del servidor mostrada en la primera conexión con la que Omar
leyó en Mint antes de aceptar. La frase de paso desbloquea la llave de Windows.

```powershell
ssh -o HostKeyAlgorithms=ssh-ed25519 -o IdentitiesOnly=yes -i "$env:USERPROFILE\.ssh\usus_mint" brutaldeath@100.67.223.36 "whoami && hostname"
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password -o NumberOfPasswordPrompts=0 brutaldeath@100.67.223.36
```

Guardar la salida del primer comando con el usuario y nombre del equipo, y la
del segundo con `Permission denied (publickey)`. Un tiempo de espera en la
segunda prueba indica un problema de conectividad y no acredita el rechazo
por método de autenticación. Omar puede corroborar el acceso con
`sudo journalctl -u ssh --since '15 minutes ago' --no-pager`.

## Resultado del 3 de diciembre de 2026

Juan aceptó la huella ED25519 que coincidía con la obtenida en Mint. Desde PowerShell, la conexión con su llave permitió ejecutar `whoami` y `hostname` y confirmar la cuenta y el equipo de destino. En un segundo intento, al deshabilitar la autenticación por llave en el cliente y solicitar contraseña, el servidor respondió `Permission denied (publickey)`.

Durante la instalación, la primera comprobación de configuración indicó que faltaba `/run/sshd`. La guía incluye la creación de ese directorio antes de validar la configuración. UFW figuraba inactivo en la consulta previa a las pruebas.
