# Study Coach worker (issue #38). Railway builds this from the repository root: see services/worker/railway.json.
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1 HF_HOME=/app/.cache/huggingface
# OCR for scanned slides, ffmpeg to decode phone audio (m4a, aac, mp3).
RUN apt-get update \
    && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-ara ffmpeg libsndfile1 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=ghcr.io/astral-sh/uv:0.11.32 /uv /usr/local/bin/uv
WORKDIR /app

# Exact versions from uv.lock, but CPU-only torch: the locked CUDA build adds several GB this server never uses.
COPY pyproject.toml uv.lock ./
# `dev` brings dvc[gdrive], used at start-up to pull the trained model weights (services/worker/models.py).
RUN uv export --locked --no-hashes --no-emit-project --extra speech --extra topics --extra asr --extra dev \
        -o /tmp/requirements.txt \
    && grep -vE '^(nvidia-|triton)' /tmp/requirements.txt > /tmp/requirements-cpu.txt \
    && pip install --index-url https://download.pytorch.org/whl/cpu --extra-index-url https://pypi.org/simple \
        -r /tmp/requirements-cpu.txt \
    && rm /tmp/requirements*.txt

COPY .dvc/config .dvc/config
COPY ml_core ml_core
COPY ml ml
COPY services/worker services/worker
# The prompt catalog (section order, temperatures, few-shot examples) is shared with the Edge Function.
COPY supabase/functions/api/prompts/catalog.json supabase/functions/api/prompts/catalog.json

# DVC runs without Git here; the model pointers (ml/data/models/*.dvc) are in the image, the weights are not.
RUN dvc config --local core.no_scm true \
    && useradd --create-home --uid 10001 app && mkdir -p /app/.cache ml/data/models \
    && chown -R app /app/.cache /app/.dvc /app/ml/data
USER app
# Model versions (KNOWLEDGE_/SPEECH_/TOPICS_MODEL_VERSION) and keys come from the service's variables.
# Trained weights are not in the image. With GDRIVE_CREDENTIALS_DATA set, the worker pulls the wanted versions
# from the team's DVC remote at start-up; without them it steps down to what it has (GET /health shows it).
# WORKER_SECRET turns on the hand-off server on $PORT for the Edge Function.
CMD ["python", "-m", "services.worker.main", "--config", "services/worker/config.yaml"]
