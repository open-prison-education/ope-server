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
# Environment overrides (optional):
#   POT_PROVIDER_VERSION   default: 2.0.2 (keep equal to ope-smc/Dockerfile
#                          and the tag in ope-smc/docker-compose-include.yml,
#                          which scripts/export_images.sh reads)
#
# Requires: docker logged in to ghcr.io with push rights, e.g.
#   echo "$GHCR_TOKEN" | docker login ghcr.io -u USERNAME --password-stdin

set -euo pipefail

REGISTRY="ghcr.io/open-prison-education"
VERSION="${POT_PROVIDER_VERSION:-2.0.2}"
SRC="brainicism/bgutil-ytdlp-pot-provider:${VERSION}"
DST="${REGISTRY}/bgutil-ytdlp-pot-provider:${VERSION}"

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
