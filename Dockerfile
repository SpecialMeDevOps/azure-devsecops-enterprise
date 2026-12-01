# syntax=docker/dockerfile:1.7

FROM python:3.12-alpine3.23 AS builder

WORKDIR /build

RUN apk add --no-cache \
    build-base \
    cargo \
    libuv-dev \
    linux-headers \
    pkgconf \
    yaml-dev

COPY requirements.txt .

RUN python -m pip wheel \
    --no-cache-dir \
    --wheel-dir=/wheelhouse \
    -r requirements.txt

FROM python:3.12-alpine3.23 AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    SECUREOPS_ENVIRONMENT=production \
    SECUREOPS_LOG_LEVEL=INFO

RUN apk upgrade --no-cache \
    && apk add --no-cache libuv yaml \
    && addgroup -S -g 10001 secureops \
    && adduser -S -D -H -u 10001 -G secureops \
        -h /nonexistent --shell /bin/false secureops

WORKDIR /app

COPY requirements.txt /tmp/requirements.txt

RUN --mount=type=bind,from=builder,source=/wheelhouse,target=/wheelhouse,ro \
    python -m pip install \
        --no-cache-dir \
        --no-index \
        --find-links=/wheelhouse \
        -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

COPY --chown=10001:10001 app/ ./app/

USER 10001:10001

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD ["python", "-c", "from urllib.request import urlopen; response = urlopen('http://127.0.0.1:8000/health', timeout=2); raise SystemExit(0 if response.status == 200 else 1)"]

CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--timeout-graceful-shutdown", "30"]
