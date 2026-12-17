# syntax=docker/dockerfile:1
# Janus simulator worker (simulation-service design §8). Build context: repository root.
#   docker build -f apps/api/simulator.Dockerfile -t janus-simulator:<commit> .
# R 4.6.1 with CRAN pinned to a dated Posit Package Manager snapshot (2026-10-28) by the rocker
# image; httk pinned below and checked at build time. Multi-arch base (linux/amd64, linux/arm64):
# on an arm64 host the packages compile from source if no binary exists.
FROM rocker/r-ver:4.6.2@sha256:8739c76d2d9316698a7145b032601f1e82249fdee34670d7b4a0a40d6bacd95a

ARG HTTK_VERSION=2.7.4
ENV DEBIAN_FRONTEND=noninteractive
# Security fixes after the base image (deploy C3: image scan in CI); the build tools stay until the
# last layer (httk and any Python wheel compile here) and are removed there.
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends python3.12 python3.12-venv \
    && rm -rf /var/lib/apt/lists/*
RUN install2.r --error --skipinstalled --ncpus -1 httk \
    && Rscript -e "stopifnot(as.character(packageVersion('httk')) == '${HTTK_VERSION}')" \
    && rm -rf /tmp/downloaded_packages

COPY --from=ghcr.io/astral-sh/uv:0.12.17 /uv /bin/
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PYTHON=python3.12 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app
COPY apps/api/pyproject.toml apps/api/uv.lock apps/api/.python-version ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev --no-install-project
COPY apps/api/janus ./janus
# The allow-list and the cited parameters; nothing else from data/ is needed.
COPY data/simulation ./data/simulation
COPY data/time_machine/compartmental_pk.csv ./data/time_machine/compartmental_pk.csv
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev

# Nothing compiles at run time (Rscript + compiled httk, Python), so the compilers and kernel
# headers (linux-libc-dev: many CVEs without an Ubuntu fix) leave the image. libgomp1/libatomic1
# are kept by hand: R loads them, and they would go as auto-installed compiler dependencies.
# APT_REFRESH (deploy.sh passes the date) reruns this layer, so a cached build still gets the
# day's security updates.
ARG APT_REFRESH=
RUN echo "apt refresh: ${APT_REFRESH}" \
    && apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-mark manual libgomp1 libatomic1 >/dev/null \
    && apt-get purge -y --auto-remove linux-libc-dev \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --system --uid 10002 --no-create-home simulator
USER simulator
ENV PATH="/app/.venv/bin:$PATH" \
    HOME=/tmp \
    TMPDIR=/tmp

CMD ["python", "-m", "janus.simulation.worker"]
