#!/bin/bash
# update_pot_provider_image.sh — Mirror the YouTube PO token provider image to
# ghcr.io/open-prison-education so it is included in air-gapped exports
# (scripts/export_images.sh).
#
# Maintainers only: pushing needs write:packages rights. Everyone else gets the
# mirrored image from ./up.sh (or docker pull). Use --no-push to only pull and
# tag locally.
#
# Usage:
#   ./ope-smc/update_pot_provider_image.sh [--no-push]
#
# The version is the ope-smc-pot-provider image tag in
# ope-smc/docker-compose-include.yml. To upgrade, change it there and run this.
#
# Requires: docker logged in to ghcr.io with push rights, e.g.
#   echo "$GHCR_TOKEN" | docker login ghcr.io -u USERNAME --password-stdin

set -euo pipefail

COMPOSE_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/docker-compose-include.yml"
DST="$(grep -E '^[[:space:]]*image:' "$COMPOSE_FILE" \
    | grep -o '[^[:space:]]*/bgutil-ytdlp-pot-provider:[^[:space:]]*' | head -n 1 || true)"
if [ -z "$DST" ]; then
    echo "Could not find the bgutil-ytdlp-pot-provider image in ${COMPOSE_FILE}" >&2
    exit 1
fi
SRC="brainicism/bgutil-ytdlp-pot-provider:${DST##*:}"

NO_PUSH=false
case "${1:-}" in
    "") ;;
    --no-push) NO_PUSH=true ;;
    *) echo "Usage: $0 [--no-push]" >&2; exit 1 ;;
esac

docker pull "$SRC"
docker tag "$SRC" "$DST"
if [ "$NO_PUSH" = true ]; then
    echo "Tagged ${DST} (push skipped)"
else
    docker push "$DST"
    echo "Pushed ${DST}"
fi
