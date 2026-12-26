#!/usr/bin/env bash
# First-time setup for the Docker install of OSPOS.
#
#   ./scripts/docker-setup.sh               # build from source (needs internet once)
#   ./scripts/docker-setup.sh --skip-build  # use an image already loaded with `docker load` (offline PC)
#
# 1. Builds the image from this repository (PHP + Composer + npm/gulp are all run inside Docker).
# 2. Creates docker-config/ (holds .env with the two runtime secrets; never copied into the image).
# 3. Generates encryption.key and throttle.key with `php spark env:provision` (idempotent).
# 4. Starts the stack.
#
# Safe to re-run: existing keys are never overwritten.

set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v docker >/dev/null 2>&1; then
    echo "Docker is not installed or not on PATH. Install Docker (with the compose plugin) first." >&2
    exit 1
fi

if [ "${1:-}" = "--skip-build" ]; then
    echo "==> Skipping build; using the existing ospos-local image"
else
    echo "==> Building the image from this repository"
    docker compose build ospos
fi

echo "==> Preparing docker-config/"
mkdir -p docker-config
chmod 700 docker-config

# env:provision is idempotent: it only creates keys that are missing and never overwrites existing ones.
echo "==> Ensuring encryption and throttle keys exist in docker-config/.env"
docker compose run --rm ospos php spark env:provision

# Lets the container's www-data user traverse the directory without listing it (see docs/INSTALL.md).
chmod 711 docker-config

echo "==> Starting the stack"
docker compose up -d

echo
echo "OSPOS is starting. Open http://localhost/ and log in as admin (change the password after first login)."
