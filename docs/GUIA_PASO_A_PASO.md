# Guia paso a paso - Pipeline CI/CD de Inventario

## 1. Objetivo
Automatizar la validacion, construccion y despliegue simulado de una aplicacion
web de inventario, usando solo herramientas gratuitas (Git, GitLab CI, Docker).

## 2. Arquitectura del flujo

    Developer --git push--> GitLab (repo)
                               |
                               v
      [lint] -> [test] -> [build_image] -> [deploy_staging]
      flake8    pytest    docker build      script simulado
                          + smoke test      + health check
                          + push registry   (solo develop/main)

Si una etapa falla, las siguientes no se ejecutan: un cambio roto nunca llega a pruebas.

## 3. Requisitos (todos gratuitos)
- Git, Python 3.12, Docker Desktop / Docker Engine
- Cuenta gratuita en gitlab.com

## 4. Pasos

### Paso 1 - Probar la aplicacion en local
    pip install -r requirements-dev.txt
    flake8 app tests
    pytest
    python -m app.main        # abrir http://localhost:5000 y /api/status
Resultado esperado: 3 pruebas pasan y `/api/status` responde "Sistema de inventario activo".

### Paso 2 - Probar el Docker en local
    docker build -t inventario .
    docker run -d -p 5000:5000 --name inv inventario
    curl http://localhost:5000/api/status
    docker rm -f inv

### Paso 3 - Versionar con Git
    git init -b main
    git add .
    git commit -m "feat: aplicacion base de inventario con pipeline CI/CD"
    git checkout -b develop

### Paso 4 - Crear el repositorio en GitLab
1. En gitlab.com: New project > Create blank project > nombre `inventario-app` (Private o Public).
2. Desmarcar "Initialize with README".
3. Conectar y subir:

       git remote add origin https://gitlab.com/<TU_USUARIO>/inventario-app.git
       git push -u origin main
       git push -u origin develop

### Paso 5 - Habilitar un Runner (ejecutor del pipeline)
**Opcion A (mas simple):** Settings > CI/CD > Runners > activar "Enable instance runners for this project".
gitlab.com puede pedir verificar la cuenta para usar los runners compartidos gratuitos.

**Opcion B (100 % local y gratis):** levantar tu propio runner con Docker.

    docker run -d --name gitlab-runner --restart always \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -v gitlab-runner-config:/etc/gitlab-runner \
      gitlab/gitlab-runner:latest

    docker exec -it gitlab-runner gitlab-runner register
    # URL: https://gitlab.com
    # Token: Settings > CI/CD > Runners > New project runner
    # Executor: docker
    # Imagen por defecto: docker:24

Luego editar `/etc/gitlab-runner/config.toml` (dentro del volumen) y dejar en la
seccion `[runners.docker]`: `privileged = true` (necesario para docker:dind).
Reiniciar: `docker restart gitlab-runner`.

### Paso 6 - Ejecutar el pipeline
Al hacer push se dispara solo. Ver en **Build > Pipelines**. Etapas:

| Etapa | Job | Que valida |
|---|---|---|
| lint | `lint` | Estilo del codigo (flake8) |
| test | `test` | Pruebas unitarias (pytest) + reporte JUnit |
| build | `build_image` | Construye imagen, la levanta, consulta `/api/status`, la publica en el Container Registry |
| deploy | `deploy_staging` | Despliegue simulado + health check (solo `develop` y `main`) |

### Paso 7 - Flujo de trabajo con ramas
    git checkout develop
    # ...modificar codigo...
    git commit -am "feat: nuevo cambio"
    git push                      # pipeline completo sobre develop
Luego crear un Merge Request develop -> main; el pipeline valida antes de fusionar.

### Paso 8 - Demostrar que el pipeline protege (prueba de fallo)
1. En `tests/test_app.py` cambiar el texto esperado a "Sistema caido".
2. `git commit -am "test: forzar fallo" && git push`
3. El job `test` falla (rojo) y `build_image` / `deploy_staging` NO se ejecutan.
4. Revertir con `git revert HEAD` y volver a subir: el pipeline queda verde.

### Paso 9 - Verificar el despliegue simulado
Abrir el job `deploy_staging` > **Browse artifacts** > `deploy.log`. Debe mostrar:
imagen usada, contenedor iniciado y "Health check OK: Sistema de inventario activo".
La URL de la imagen publicada esta en Deploy > Container Registry.

### Paso 10 - (Alternativa) Jenkins
El archivo `Jenkinsfile` replica el mismo flujo. Para probarlo gratis:

    docker run -d --name jenkins -p 8081:8080 -u root \
      -v jenkins_home:/var/jenkins_home \
      -v /var/run/docker.sock:/var/run/docker.sock \
      jenkins/jenkins:lts-jdk17

Instalar los plugins "Docker Pipeline" y "Pipeline", crear un job tipo *Pipeline from SCM*
apuntando al repositorio, y ejecutar. (Requiere Docker CLI dentro del contenedor de Jenkins.)

## 5. Estructura del proyecto

    inventario-app/
    |- app/main.py              API + pagina principal
    |- tests/test_app.py        pruebas automatizadas
    |- scripts/deploy_staging.sh  despliegue simulado
    |- Dockerfile               empaquetado
    |- .gitlab-ci.yml           pipeline principal
    |- Jenkinsfile              pipeline alternativo
    |- requirements*.txt, pytest.ini, .flake8
    |- docs/GUIA_PASO_A_PASO.md

## 6. Evidencias sugeridas para el informe
1. Captura del repositorio con las ramas `main` y `develop`.
2. Captura del pipeline verde con las 4 etapas.
3. Captura del pipeline fallido (Paso 8) con etapas posteriores omitidas.
4. Captura de `deploy.log`.
5. Captura del Container Registry con la imagen.

## 7. Problemas comunes
| Sintoma | Causa / solucion |
|---|---|
| Job queda "pending / stuck" | No hay runner activo (Paso 5) |
| `Cannot connect to the Docker daemon at tcp://docker:2375` | Runner sin `privileged = true` |
| `ModuleNotFoundError: app` | Falta `pytest.ini` con `pythonpath = .` |
| `denied` al hacer push de la imagen | Container Registry deshabilitado en el proyecto |
| Falla el curl del smoke test | Aumentar el `sleep` o revisar `docker logs inv` |

## 8. Conclusiones
El pipeline automatiza la validacion de cada cambio, reduce errores humanos al
desplegar y deja trazabilidad (commits, reportes, logs e imagenes versionadas por SHA).
