# Imagen de producción de Inventario Express
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

# Se copian primero las dependencias para aprovechar el caché de capas
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/ ./app/

# Ejecución sin privilegios
RUN useradd --create-home --shell /usr/sbin/nologin appuser \
    && chown -R appuser:appuser /app
USER appuser

EXPOSE 5000

# Salud del contenedor (python ya está en la imagen; no requiere curl)
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:5000/api/status',timeout=3).status==200 else 1)"

# Se usa 1 worker con 4 hilos porque INVENTARIO vive en memoria del proceso
CMD ["gunicorn", "--bind", "0.0.0.0:5000", \
     "--workers", "1", "--threads", "4", "--timeout", "60", \
     "--access-logfile", "-", "--error-logfile", "-", "app.main:app"]
