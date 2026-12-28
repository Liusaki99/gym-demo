#!/usr/bin/env bash
# Instala o actualiza Gym Demo. Solo toca el proyecto "gym-demo".
#   bash deploy.sh               ultima version
#   bash deploy.sh sha-abc1234   una version concreta (para revertir)
set -euo pipefail
cd "$(dirname "$0")"
umask 077
if [ -f .docker/config.json ]; then export DOCKER_CONFIG="$PWD/.docker"; fi

OWNER_DEFAULT="liusaki99"
dc() { docker compose -p gym-demo "$@"; }
setenv() { sed -i "s|^$1=.*|$1=$2|" .env; }

if [ ! -f .env ]; then
  cat > .env <<ENV
GHCR_OWNER=$OWNER_DEFAULT
IMAGE_TAG=demo
HOST_PORT=8090
RP_ID=gym.yoliwa.com
ORIGIN=https://gym.yoliwa.com
RP_NAME=Gym Demo
DEFAULT_LANG=es
TRAINERS=on
TRAINERS_LEAD_ACCESS=row
FIRST_USER_ADMIN=1
PASSWORD_LOGIN=1
ALLOW_GUEST=0
COACH_DISABLED=1
INVITE_ONLY=0
ENV
  echo "Creado .env"
fi
setenv IMAGE_TAG "${1:-demo}"

if [ -f data/db.json ] && [ -n "$(dc ps -q --status running api)" ]; then
  mkdir -p backups
  copia="backups/data-$(date +%Y%m%d-%H%M%S).tgz"
  dc exec -T api tar czf - -C / data > "$copia"
  ls -1t backups/data-*.tgz | tail -n +8 | xargs -r rm --
  echo "Respaldo: $copia"
fi

dc pull
dc up -d --wait --wait-timeout 180

# Primera vez: crea la cuenta administradora y despues cierra el registro abierto.
if grep -q '^INVITE_ONLY=0' .env; then
  read -r -p "Nombre del administrador [Admin Demo]: " nombre
  read -r -s -p "Contrasena del administrador (minimo 10 caracteres): " clave; echo
  printf '%s\n%s' "${nombre:-Admin Demo}" "$clave" | dc exec -T api node -e '
    const [name, password] = require("fs").readFileSync(0, "utf8").split("\n");
    fetch("http://127.0.0.1:3000/api/register/password", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name, password })
    }).then(async r => {
      if (!r.ok) { console.error("No se creo la cuenta:", await r.text()); process.exit(1); }
      console.log("Cuenta administradora creada");
    }).catch(e => { console.error(e.message); process.exit(1); });'
  setenv INVITE_ONLY 1
  dc up -d --wait --wait-timeout 180
fi

dc ps
echo "Listo: https://gym.yoliwa.com"
