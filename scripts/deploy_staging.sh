#!/usr/bin/env bash
# Despliegue SIMULADO en "staging": descarga la imagen, levanta el contenedor
# y verifica que el sistema responda. Deja evidencia en deploy.log
set -euo pipefail

IMAGE="${1:?Uso: deploy_staging.sh <imagen:tag>}"
HEALTH_HOST="${HEALTH_HOST:-localhost}"
PORT="${PORT:-8080}"
NAME="inventario-staging"
LOG="deploy.log"

log() { echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }

: > "$LOG"
log "Iniciando despliegue simulado en STAGING"
log "Imagen: $IMAGE"

docker pull "$IMAGE" 2>&1 | tee -a "$LOG" || log "Aviso: no se pudo hacer pull, se usa imagen local"
docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" -p "$PORT:5000" "$IMAGE" | tee -a "$LOG"

log "Esperando a que la aplicacion arranque..."
for i in $(seq 1 15); do
  if curl -sf "http://$HEALTH_HOST:$PORT/api/status" -o /tmp/resp.json; then
    log "Health check OK: $(cat /tmp/resp.json)"
    log "Despliegue en staging COMPLETADO"
    exit 0
  fi
  sleep 2
done

log "ERROR: la aplicacion no respondio"
docker logs "$NAME" | tee -a "$LOG" || true
exit 1
