#!/usr/bin/env bash
# ============================================================================
# setup_ec2.sh — Prepara la instancia EC2 (Ubuntu 24.04 LTS) para
#                Inventario Express: Docker + Nginx + seguridad + swap.
# Uso en el servidor:  sudo bash setup_ec2.sh
# ============================================================================
set -euo pipefail

USUARIO_APP="${USUARIO_APP:-ubuntu}"
PUERTO_APP="${PUERTO_APP:-5000}"
NOMBRE_SITIO="${NOMBRE_SITIO:-_}"

log() { echo -e "\n\033[1;32m[setup]\033[0m $*"; }

if [[ $EUID -ne 0 ]]; then
  echo "Este script debe ejecutarse con sudo." >&2
  exit 1
fi

log "1/8 Actualizando el sistema operativo"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get upgrade -y

log "2/8 Instalando herramientas base (curl, git, nginx, fail2ban)"
apt-get install -y ca-certificates curl gnupg git nginx fail2ban python3-systemd

log "3/8 Instalando Docker Engine desde el repositorio oficial"
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker
usermod -aG docker "$USUARIO_APP"

log "4/8 Creando memoria swap de 2 GB (instancias micro tienen 1 GB de RAM)"
if ! swapon --show | grep -q '/swapfile'; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

log "5/8 Configurando Nginx como proxy inverso (80 -> 127.0.0.1:${PUERTO_APP})"
cat > /etc/nginx/sites-available/inventario <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name ${NOMBRE_SITIO};

    access_log /var/log/nginx/inventario.access.log;
    error_log  /var/log/nginx/inventario.error.log;

    location / {
        proxy_pass http://127.0.0.1:${PUERTO_APP};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 60s;
    }
}
EOF
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/inventario /etc/nginx/sites-enabled/inventario
nginx -t
systemctl enable --now nginx
systemctl reload nginx

log "6/8 Endureciendo SSH (sin root, sin contraseñas) y activando fail2ban"
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/99-inventario.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
X11Forwarding no
MaxAuthTries 3
EOF
systemctl reload ssh 2>/dev/null || systemctl restart ssh

cat > /etc/fail2ban/jail.local <<'EOF'
[sshd]
enabled  = true
backend  = systemd
maxretry = 5
findtime = 10m
bantime  = 1h
EOF
systemctl enable --now fail2ban
systemctl restart fail2ban

log "7/8 Creando carpeta de trabajo y bitácora de despliegues"
install -d -o "$USUARIO_APP" -g "$USUARIO_APP" "/home/${USUARIO_APP}/inventario"
touch "/home/${USUARIO_APP}/inventario/deploy.log"
chown "$USUARIO_APP:$USUARIO_APP" "/home/${USUARIO_APP}/inventario/deploy.log"

log "8/8 Verificación final"
docker --version
docker compose version
nginx -v
systemctl is-active docker nginx fail2ban
free -h
echo -e "\nServidor listo. Cierra la sesión SSH y vuelve a entrar para que el grupo 'docker' aplique."
