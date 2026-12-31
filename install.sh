#!/usr/bin/env bash
# Friends / PHPNuxBill installer
# - panel in Docker on port 8080
# - MySQL 8 in its own container on 127.0.0.1:3307 (never 3306: SAS owns that)
# - everything under /opt/nuxbill, nothing outside it is touched
set -euo pipefail

APP_DIR="/opt/nuxbill"
PANEL_PORT="${PANEL_PORT:-8090}"
DB_HOST_PORT="${DB_HOST_PORT:-3307}"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# the repo may hold the package as a tarball instead of loose folders
if [ ! -d "$SRC_DIR/deploy" ] && [ -f "$SRC_DIR/nuxbill-friends.tar.gz" ]; then
  SRC_DIR="/tmp/nuxbill-src.$$"
  mkdir -p "$SRC_DIR"
  tar xzf "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/nuxbill-friends.tar.gz" -C "$SRC_DIR"
fi

say() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }
die() { printf "\n\033[1;31mERROR: %s\033[0m\n" "$*" >&2; exit 1; }

say "Checking docker"
command -v docker >/dev/null 2>&1 || die "docker is not installed"
if docker compose version >/dev/null 2>&1; then
  DC="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
  DC="docker-compose"
else
  die "neither 'docker compose' nor 'docker-compose' found"
fi
echo "using: $DC"

say "Checking ports"
# this server already runs sas-go on 8080/8081/8880, apache on 80/443 and MySQL 5.7 on 3306.
# the panel takes 8090 and its own MySQL takes 127.0.0.1:3307; nothing else is touched.
# a port held by our own containers means this is an update, not a fresh install
port_owner() {
  local cid
  cid="$(docker ps -q --filter "publish=$1" 2>/dev/null | head -1)"
  if [ -n "$cid" ]; then
    docker inspect -f '{{.Name}}' "$cid" 2>/dev/null | sed 's|^/||'
  fi
}
for p in "$PANEL_PORT" "$DB_HOST_PORT"; do
  if ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$p$"; then
    owner="$(port_owner "$p")"
    if [ -z "$owner" ] && docker ps --format '{{.Names}}' 2>/dev/null | grep -q '^nuxbill-'; then
      owner="nuxbill-containers"
    fi
    case "$owner" in
      nuxbill-*) echo "port $p is held by $owner (this install) - updating in place" ;;
      *) die "port $p is already in use on this server${owner:+ by $owner}" ;;
    esac
  fi
done
if [ "$PANEL_PORT" = "8080" ] || [ "$PANEL_PORT" = "8081" ] || [ "$PANEL_PORT" = "8880" ]; then
  die "port $PANEL_PORT belongs to sas-go on this server, pick another (default is 8090)"
fi
if [ "$DB_HOST_PORT" = "3306" ]; then
  die "port 3306 is the SAS MySQL 5.7 server, never use it (default is 3307)"
fi
echo "ports $PANEL_PORT (panel) and $DB_HOST_PORT (panel MySQL) are free"

if [ -f "$APP_DIR/.env" ]; then
  say "Updating the existing install in $APP_DIR (database and backups are kept)"
fi

say "Copying files to $APP_DIR"
mkdir -p "$APP_DIR/data/db" "$APP_DIR/data/backups" "$APP_DIR/schema"
cp -a "$SRC_DIR/deploy" "$APP_DIR/"
cp -a "$SRC_DIR/docker-compose.yml" "$APP_DIR/"
cp -a "$SRC_DIR/schema/." "$APP_DIR/schema/"
cp -a "$SRC_DIR/README.md" "$APP_DIR/" 2>/dev/null || true

if [ -f "$APP_DIR/.env" ]; then
  say "Keeping the existing .env (database password stays the same)"
else
  say "Creating .env with a new database password"
  PASS="$(openssl rand -hex 16 2>/dev/null || head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  cat > "$APP_DIR/.env" <<ENV
DB_NAME=nuxbill
DB_PASS=${PASS}
DB_HOST_PORT=${DB_HOST_PORT}
PANEL_PORT=${PANEL_PORT}
ENV
  chmod 600 "$APP_DIR/.env"
fi

cd "$APP_DIR"

say "Building the panel image (first time takes a few minutes)"
$DC build

say "Starting MySQL and the panel"
$DC up -d --force-recreate

say "Waiting for the panel"
if command -v curl >/dev/null 2>&1; then
  for i in $(seq 1 60); do
    code="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${PANEL_PORT}/admin" || true)"
    if [ "$code" = "200" ] || [ "$code" = "301" ] || [ "$code" = "302" ]; then
      break
    fi
    sleep 5
  done
else
  echo "curl not found, waiting 40s for the containers to come up"
  sleep 40
fi

IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
say "Done"
cat <<EOF

  Panel:   http://${IP:-<server-ip>}:${PANEL_PORT}/admin
  User:    admin
  Pass:    admin      <-- change it from Settings > Change Password

  Files:   ${APP_DIR}
  Backups: ${APP_DIR}/data/backups   (daily 02:30, last 7 kept)
  MySQL:   127.0.0.1:${DB_HOST_PORT} only (SAS MySQL 5.7 on 3306 is untouched)

  Useful:
    cd ${APP_DIR} && $DC ps
    cd ${APP_DIR} && $DC logs -f panel
    cd ${APP_DIR} && $DC restart panel

EOF
