# Inventario App - Pipeline CI/CD

Aplicacion web simulada de inventario (Flask) con pipeline de CI/CD en GitLab CI
(alternativa: Jenkinsfile). Guia completa en `docs/GUIA_PASO_A_PASO.md`.

## Endpoints
- `GET /` pagina principal
- `GET /api/status` -> `{"mensaje": "Sistema de inventario activo"}`
- `GET /api/productos` listado de ejemplo

## Uso local
    pip install -r requirements-dev.txt
    flake8 app tests && pytest
    docker build -t inventario .
    docker run -p 5000:5000 inventario

## Pipeline
lint -> test -> build_image -> deploy_staging (simulado)
