# Study Coach API (/api/v1). Railway builds this from the repository root: see services/api/railway.json.
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
COPY --from=ghcr.io/astral-sh/uv:0.11.32 /uv /usr/local/bin/uv
WORKDIR /app

# Exact versions from uv.lock, installed into the image's Python. The shared readiness calculator and row
# schemas use only the standard library, so the project's ML dependencies are left out.
COPY pyproject.toml uv.lock ./
RUN uv export --locked --no-hashes --no-emit-project --extra api \
        --prune numpy --prune pandas --prune pyarrow --prune scikit-learn --prune pyyaml -o /tmp/requirements.txt \
    && pip install -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

COPY services/api services/api
COPY ml_core/__init__.py ml_core/schemas.py ml_core/
COPY ml_core/knowledge/__init__.py ml_core/knowledge/readiness.py ml_core/knowledge/

RUN useradd --create-home --uid 10001 app
USER app
# Railway sets PORT; secrets come only from the service's variables.
CMD ["sh", "-c", "exec uvicorn services.api.main:app --host 0.0.0.0 --port ${PORT:-8000} --proxy-headers"]
