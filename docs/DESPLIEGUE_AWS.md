### Despliegue automático en AWS EC2 — Inventario Express

**1. Objetivo**
Extender el pipeline del caso de estudio para que el despliegue deje de ser simulado: cada cambio aprobado en la rama `main` se publica automáticamente en una instancia EC2 de AWS accesible desde Internet.

**2. Arquitectura**
Repositorio y CI/CD en GitHub.com (`.github/workflows/ci-cd.yml` con lint, test, build y deploy) → GitHub Container Registry (`ghcr.io`) → instancia EC2 con Ubuntu Server (Ubuntu 26.04.1 LTS), Docker y Nginx. Nginx escucha en el puerto 80 y redirige al contenedor en `127.0.0.1:5000`, donde Gunicorn sirve la aplicación Flask. El job `deploy_ec2` se conecta por SSH con una clave exclusiva del pipeline (`inventario_ci`), descarga la imagen etiquetada con los primeros 8 caracteres del SHA del commit, reemplaza el contenedor y valida `/api/status` (se conservan además `.gitlab-ci.yml` y `Jenkinsfile` como alternativas declarativas).

**3. Componentes**

| Componente | Servicio | Función |
|---|---|---|
| Repositorio + CI | GitHub.com / GitHub Actions | Código, pipeline de 4 etapas y artefactos |
| Registro de imágenes | GitHub Container Registry (`ghcr.io`) | Imágenes Docker versionadas por commit |
| Cómputo | AWS EC2 (Ubuntu 26.04.1 LTS) | Ejecuta el contenedor y el proxy web |
| Red | Security Group en AWS | Puertos 22 (SSH) y 80 (HTTP) |
| Ejecución | Docker + Gunicorn (`1 worker`, `4 threads`) | Aislamiento y arranque reproducible |
| Entrada | Nginx (`1.28.3`) | Proxy inverso `80` → `127.0.0.1:5000` |
| Verificación | `scripts/deploy_ec2.sh` | Health check, bitácora y rollback automático |

**4. Pasos realizados**
1. Creación de la instancia EC2 en AWS, par de claves `.pem` y Security Group (puertos 22 y 80).
2. Conexión por SSH desde PowerShell tras mover la llave a `%USERPROFILE%\claves\` y restringir permisos con `icacls`.
3. Ejecución de `scripts/setup_ec2.sh`: instalación de Docker Engine (`29.10.2`), Nginx (`1.28.3`), swap de 2 GB, endurecimiento de SSH y activación de `fail2ban`.
4. Ajuste del `Dockerfile` (usuario sin privilegios `appuser`, Gunicorn y `HEALTHCHECK`).
5. Creación de la clave SSH exclusiva del pipeline (`inventario_ci`) y autorización de su `.pub` en `~/.ssh/authorized_keys` del servidor.
6. Configuración de permisos de Actions (`Read and write permissions`) y secrets en GitHub (`EC2_HOST`, `EC2_USER`, `SSH_PRIVATE_KEY` y `SSH_KNOWN_HOSTS`).
7. Incorporación del workflow `.github/workflows/ci-cd.yml` y del script `scripts/deploy_ec2.sh` con health check y rollback automático.
8. Push a `main`, ejecución en verde de las 4 etapas y verificación pública en `http://3.144.155.229/`.

**5. Automatización**
`1. Lint (flake8)` y `2. Test (pytest)` corren en cualquier rama y en Pull Requests; `3. Build + GHCR` corre en `develop` y `main` (incluyendo prueba de humo dentro del contenedor antes de publicar); `4. Deploy real en EC2` es automático en `main` y bajo demanda (`workflow_dispatch`) en `develop`. Si `lint` o `test` fallan, no se construye ni se despliega. La imagen se etiqueta con el hash corto del commit (`${GITHUB_SHA::8}`) y `latest`, y `concurrency: ec2-produccion` impide dos despliegues simultáneos.

**6. Verificación**
`GET /api/status` responde `200` con `{"mensaje":"Sistema de inventario activo"}`, el dashboard carga en `http://3.144.155.229/` y las operaciones `POST` y `PATCH` sobre `/api/productos` responden `201` y `200`. La bitácora queda guardada en `~/inventario/deploy.log` en el servidor y se sube como artefacto (`deploy-log`) junto con el reporte de pruebas (`junit-report`).

**7. Seguridad aplicada**
Claves SSH separadas (administración y CI/CD), acceso SSH sin root ni contraseñas, `fail2ban` activo, contenedor sin privilegios publicado únicamente en `127.0.0.1:5000`, `GITHUB_TOKEN` con permisos por job (`packages: write` solo en build y `packages: read` en deploy), secrets cifrados en GitHub y exclusión de llaves `.pem`/`.ppk` mediante `.gitignore` y `.dockerignore`.

**8. Dificultades y soluciones**

| Dificultad | Solución |
|---|---|
| `WARNING: UNPROTECTED PRIVATE KEY FILE` al conectar por SSH desde Windows (`CodexSandboxUsers`) | Mover la clave `.pem` a `%USERPROFILE%\claves\` y limpiar permisos heredados con `icacls ... /inheritance:r /grant:r "$($env:USERNAME):(R)"` |
| Error de validación YAML al usar `secrets.*` en `environment.url` y `jobs.<id>.env` | Mover las referencias `${{ secrets.* }}` al bloque `env:` dentro de cada `step` |
| `error from registry: denied` al publicar la imagen en `ghcr.io` | Habilitar `Read and write permissions` en `Settings → Actions → General → Workflow permissions` |
| `No ED25519 host key is known` en el job `deploy_ec2` | Verificar con `ssh-keygen -F` si existe clave `ssh-ed25519` en `known_hosts` y obtenerla con `ssh-keyscan -T 10 -t ed25519,ecdsa,rsa -H` cuando falte |
| Persistencia en memoria dividida entre workers de Gunicorn | Configurar `--workers 1 --threads 4` en el `Dockerfile` para que las peticiones compartan la lista `INVENTARIO` en memoria |

**9. Conclusiones**
El paso de un despliegue simulado a uno real demostró que la misma arquitectura de pipeline sirve para ambos entornos cambiando únicamente el job final de entrega. La publicación pasó de pasos manuales en servidor a un flujo automatizado por `git push` o Pull Request, con compuerta de calidad (`flake8` y `pytest`), trazabilidad por commit, bitácora de despliegue y rollback automático ante fallos.

**10. Enlaces**
Repositorio: `https://github.com/rmoran17/inventario-app` · Aplicación: `http://3.144.155.229/` *(IP pública sujeta a cambio si se detiene e inicia la instancia)*
