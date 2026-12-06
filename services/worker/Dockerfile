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
RUN uv export --locked --no-hashes --no-emit-project --extra speech --extra topics --extra asr \
        -o /tmp/requirements.txt \
    && grep -vE '^(nvidia-|triton)' /tmp/requirements.txt > /tmp/requirements-cpu.txt \
    && pip install --index-url https://download.pytorch.org/whl/cpu --extra-index-url https://pypi.org/simple \
        -r /tmp/requirements-cpu.txt \
    && rm /tmp/requirements*.txt

COPY ml_core ml_core
COPY ml ml
COPY services/worker services/worker

RUN useradd --create-home --uid 10001 app && mkdir -p /app/.cache && chown -R app /app/.cache
USER app
# Model versions (KNOWLEDGE_/SPEECH_/TOPICS_MODEL_VERSION) and keys come from the service's variables.
# Trained weights are not in the image: staging starts on `stub` (README 5.4).
CMD ["python", "-m", "services.worker.main", "--config", "services/worker/config.yaml"]
