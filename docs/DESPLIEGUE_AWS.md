### Despliegue automático en AWS EC2 — Inventario Express

**1. Objetivo**
Extender el pipeline del caso de estudio para que el despliegue deje de ser simulado: cada cambio aprobado en la rama `main` se publica automáticamente en una instancia EC2 accesible desde Internet.

**2. Arquitectura**
Repositorio y CI/CD en GitLab.com (lint, test, build y deploy) → Container Registry de GitLab → instancia EC2 Ubuntu 24.04 (`t3.micro`, us-east-1) con Docker y Nginx. Nginx escucha en el puerto 80 y redirige al contenedor en `127.0.0.1:5000`, donde Gunicorn sirve la aplicación Flask. El job de despliegue se conecta por SSH con una clave exclusiva del pipeline, descarga la imagen etiquetada con el hash del commit, reemplaza el contenedor y valida `/api/status`.

**3. Componentes**

| Componente | Servicio | Función |
|---|---|---|
| Repositorio + CI | GitLab.com | Código, pipeline y runners |
| Registro de imágenes | GitLab Container Registry | Imágenes versionadas por commit |
| Cómputo | EC2 `t3.micro` Ubuntu 24.04 | Ejecuta la aplicación |
| Red | Security Group `inventario-sg` | Puertos 22 (SSH) y 80 (HTTP) |
| Ejecución | Docker + Gunicorn | Aislamiento y arranque reproducible |
| Entrada | Nginx | Proxy inverso 80 → 5000 |
| Verificación | `deploy_ec2.sh` | Health check, bitácora y rollback |

**4. Pasos realizados**
1. Creación del par de claves y del grupo de seguridad.
2. Lanzamiento de la instancia EC2 con Ubuntu 24.04 y 20 GiB gp3.
3. Ejecución de `setup_ec2.sh`: Docker, Nginx, swap de 2 GB, endurecimiento de SSH y fail2ban.
4. Ajuste del `Dockerfile` (usuario sin privilegios, Gunicorn y HEALTHCHECK).
5. Creación del deploy token de solo lectura y de la clave SSH del pipeline.
6. Configuración de las variables CI/CD en GitLab.
7. Incorporación de la etapa `deploy_ec2` y del script con health check y rollback.
8. Push a `main`, pipeline en verde y verificación pública.

**5. Automatización**
`lint` y `test` corren en cualquier rama; `build_image` en `develop` y `main`; `deploy_ec2` es automático en `main` y manual en `develop`. Si lint o test fallan, no se construye ni se despliega. La imagen se etiqueta con `$CI_COMMIT_SHORT_SHA`, lo que da trazabilidad y permite volver a una versión anterior. `resource_group` impide despliegues simultáneos.

**6. Verificación**
`GET /api/status` responde `200` con `{"mensaje":"Sistema de inventario activo"}`, el dashboard carga en `http://<IP-pública>/` y las operaciones POST y PATCH sobre `/api/productos` responden 201 y 200. La bitácora queda en `~/inventario/deploy.log` y como artefacto del job.

**7. Seguridad aplicada**
Claves SSH separadas (administración y CI), sin contraseñas ni root por SSH, fail2ban, contenedor sin privilegios publicado solo en localhost, token de registry de solo lectura, variables enmascaradas y `.pem` excluida del repositorio.

**8. Dificultades y soluciones** *(completa con las reales del grupo)*

| Dificultad | Solución |
|---|---|
| El runner de GitLab no alcanzaba el puerto 22 con “Mi IP” | Regla 22 abierta + endurecimiento; alternativa con runner dentro del EC2 |
| `permission denied` al usar Docker por SSH | Añadir el usuario al grupo `docker` y reconectar |
| La IP pública cambiaba al reiniciar | Actualizar `EC2_HOST` o usar Elastic IP / DuckDNS |
| Health check fallaba por arranque lento | 15 reintentos cada 3 s y rollback automático |

**9. Conclusiones**
El paso de un despliegue simulado a uno real confirmó que el mismo diseño de pipeline sirve para ambos casos: solo cambió el job final. La entrega pasó de un procedimiento manual a un proceso de un solo `git push`, con trazabilidad por commit, verificación de salud y reversión automática ante fallos.

**10. Enlaces**
Repositorio: `https://gitlab.com/<grupo>/inventario-app` · Aplicación: `http://<IP-pública>/`
