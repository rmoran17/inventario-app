#!/usr/bin/env bash
# ============================================================================
# deploy_ec2.sh — Despliegue de Inventario Express EN LA INSTANCIA EC2.
# Lo envía y ejecuta el job deploy_ec2 mediante SSH.
# Variables de entrada: IMAGEN (obligatoria), CONTENEDOR, PUERTO_APP, INTENTOS
# Hace: pull -> reemplazo del contenedor -> health check -> rollback si falla.
# ============================================================================
set -euo pipefail

IMAGEN="${IMAGEN:?Falta la variable IMAGEN}"
CONTENEDOR="${CONTENEDOR:-inventario}"
PUERTO_APP="${PUERTO_APP:-5000}"
INTENTOS="${INTENTOS:-15}"
ESPERA="${ESPERA:-3}"
CARPETA="$HOME/inventario"
LOG="$CARPETA/deploy.log"
URL_HEALTH="http://127.0.0.1:${PUERTO_APP}/api/status"

mkdir -p "$CARPETA"
touch "$LOG"

registrar() { echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*" | tee -a "$LOG"; }

health() {
  local i=1
  while [ "$i" -le "$INTENTOS" ]; do
    if curl -fsS --max-time 5 "$URL_HEALTH" >/dev/null 2>&1; then
      return 0
    fi
    registrar "Intento ${i}/${INTENTOS}: la aplicación aún no responde, reintentando..."
    sleep "$ESPERA"
    i=$((i + 1))
  done
  return 1
}

arrancar() {
  local imagen="$1"
  docker rm -f "$CONTENEDOR" >/dev/null 2>&1 || true
  docker run -d --name "$CONTENEDOR" \
    --restart unless-stopped \
    --publish "127.0.0.1:${PUERTO_APP}:5000" \
    --memory 384m --memory-swap 512m \
    --log-opt max-size=10m --log-opt max-file=3 \
    "$imagen" >/dev/null
}

registrar "==================== INICIO DE DESPLIEGUE ===================="
registrar "Host: $(hostname) | Usuario: $(whoami)"
registrar "Imagen objetivo: ${IMAGEN}"

IMAGEN_ANTERIOR="$(docker inspect --format '{{.Config.Image}}' "$CONTENEDOR" 2>/dev/null || true)"
registrar "Imagen anterior: ${IMAGEN_ANTERIOR:-ninguna (primer despliegue)}"

registrar "Descargando imagen desde el Container Registry..."
docker pull "$IMAGEN"

registrar "Reemplazando el contenedor '${CONTENEDOR}'..."
arrancar "$IMAGEN"

if health; then
  registrar "Health check correcto: $(curl -fsS "$URL_HEALTH")"
  registrar "Despliegue EXITOSO de ${IMAGEN}"
  docker ps --filter "name=${CONTENEDOR}" \
    --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}' | tee -a "$LOG"
  docker image prune -f >/dev/null 2>&1 || true
  registrar "==================== FIN DE DESPLIEGUE ====================="
  exit 0
fi

registrar "ERROR: la aplicación no respondió tras ${INTENTOS} intentos."
docker logs --tail 50 "$CONTENEDOR" 2>&1 | tee -a "$LOG" || true

if [ -n "$IMAGEN_ANTERIOR" ]; then
  registrar "Iniciando ROLLBACK automático a ${IMAGEN_ANTERIOR}"
  arrancar "$IMAGEN_ANTERIOR"
  if health; then
    registrar "Rollback EXITOSO: el servicio quedó en la versión anterior."
  else
    registrar "Rollback FALLIDO: se requiere intervención manual."
  fi
else
  registrar "No existe una versión anterior a la cual volver."
fi

registrar "==================== DESPLIEGUE FALLIDO ======================"
exit 1
