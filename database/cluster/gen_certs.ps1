# Genera certificados TLS en Windows usando OpenSSL dentro de Docker (sin instalar OpenSSL)
$CertDir = Join-Path $PSScriptRoot "certs"
New-Item -ItemType Directory -Force -Path $CertDir | Out-Null

docker run --rm -v "${CertDir}:/certs" alpine:3.20 sh -c `
  "apk add --no-cache openssl >/dev/null && openssl req -new -x509 -days 365 -nodes -subj '/C=MX/ST=Aguascalientes/L=Aguascalientes/O=USUS/CN=usus-cluster' -out /certs/server.crt -keyout /certs/server.key"

Write-Host "Certificados TLS generados en $CertDir"
