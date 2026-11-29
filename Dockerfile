# Stage 1: install the libraries and the app into a virtual environment
FROM python:3.12-slim AS build

COPY --from=ghcr.io/astral-sh/uv:0.13.6 /uv /bin/uv
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=0
WORKDIR /app

# Libraries first, so Docker reuses this layer when only the code changes
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

COPY README.md ./
COPY src ./src
RUN uv sync --locked --no-dev --no-editable

# Stage 2: the image that actually runs (no uv, no tests)
FROM python:3.12-slim

RUN useradd --system --no-create-home appuser
WORKDIR /app
COPY --from=build /app/.venv /app/.venv
ENV PATH="/app/.venv/bin:$PATH" PYTHONUNBUFFERED=1

USER appuser
EXPOSE 8080

# Cloud Run sets PORT; "exec" lets uvicorn receive the stop signal
CMD ["sh", "-c", "exec uvicorn gcpbasicdeployment.main:app --host 0.0.0.0 --port ${PORT:-8080}"]
