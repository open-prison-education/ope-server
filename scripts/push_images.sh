#!/bin/bash
# push_images.sh — Push locally built OPE images to GHCR.
#
# Compose tags images this repository builds as
# ghcr.io/open-prison-education/<name>:release (a few use :latest).
# This script reads those names from each service's docker-compose-include.yml
# and pushes the ones that exist locally. It skips images that have not been
# built on this machine.
#
# Mirrored images (monitoring, Penpot, and their databases, plus the SMC
# YouTube PO token provider) are pushed by
# ope-monitoring/update_monitoring_images.sh, ope-penpot/update_penpot_images.sh,
# and ope-smc/update_pot_provider_image.sh. After bumping the provider version,
# push that mirror before ./up.sh can pull it.
#
# Usage:
#   echo "$GHCR_TOKEN" | docker login ghcr.io -u USERNAME --password-stdin
#   ./scripts/rebuild.sh && docker compose build
#   ./scripts/push_images.sh [--dry-run] [image ...]
#
# `docker compose build` and `./up.sh b` only build services enabled in
# config.yml. `./up.sh b` also starts the stack and removes orphaned containers.
#
# The GHCR token needs the write:packages scope.
#
# Options:
#   --dry-run   Show what would be pushed without contacting the registry
#
# Image names limit the push to those images. Each name may be the short
# service name (ope-smc), name:tag (ope-smc:release), or the full reference.

set -euo pipefail

REGISTRY="ghcr.io/open-prison-education"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

DRY_RUN=false
FILTERS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=true; shift ;;
        -h|--help)
            echo "Usage: $0 [--dry-run] [image ...]"
            echo ""
            echo "Push locally built ${REGISTRY} images."
            echo "Images that are not present locally are skipped."
            echo "Pass image names to push only those (ope-smc, ope-smc:release,"
            echo "or the full ${REGISTRY}/ope-smc:release reference)."
            echo ""
            echo "Log in first (PAT with write:packages):"
            echo '  echo "$GHCR_TOKEN" | docker login ghcr.io -u USERNAME --password-stdin'
            echo ""
            echo "Options:"
            echo "  --dry-run   Print actions without pushing"
            exit 0 ;;
        --)
            shift
            FILTERS+=("$@")
            break ;;
        -*)
            echo "Unknown option: $1" >&2
            exit 1 ;;
        *)
            FILTERS+=("$1")
            shift ;;
    esac
done

if ! command -v docker &>/dev/null; then
    echo "ERROR: docker is not installed or not in PATH." >&2
    exit 1
fi

if ! docker info >/dev/null 2>&1; then
    echo "ERROR: docker is not running, or this user cannot talk to the daemon." >&2
    exit 1
fi

# Services that set `build:` contribute their ghcr.io image. The key may be a
# path on the same line (`build: ./ope-foo`) or a mapping (`build:` with
# `context:` on the following lines). Other services in the same file (jobs
# that reuse an image, upstream mirrors) are ignored.
collect_built_images() {
    local file line svc_has_build svc_image image files
    shopt -s nullglob
    files=("$ROOT"/ope-*/docker-compose-include.yml)
    shopt -u nullglob
    if [[ ${#files[@]} -eq 0 ]]; then
        echo "ERROR: no docker-compose-include.yml files found under $ROOT" >&2
        exit 1
    fi

    for file in "${files[@]}"; do
        svc_has_build=false
        svc_image=""
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "$line" =~ ^[[:space:]]{4}[^[:space:]#][^:]*:[[:space:]]*$ ]]; then
                if [[ "$svc_has_build" == true && -n "$svc_image" ]]; then
                    printf '%s\n' "$svc_image"
                fi
                svc_has_build=false
                svc_image=""
            elif [[ "$line" =~ ^[[:space:]]+build:[[:space:]]*(#.*)?$ ]] || [[ "$line" =~ ^[[:space:]]+build:[[:space:]]+[^[:space:]#] ]]; then
                svc_has_build=true
            elif [[ "$line" =~ ^[[:space:]]+image:[[:space:]]*(.*)$ ]]; then
                image="${BASH_REMATCH[1]}"
                image="${image%%#*}"
                image="${image//\"/}"
                image="${image//\'/}"
                image="${image#"${image%%[![:space:]]*}"}"
                image="${image%"${image##*[![:space:]]}"}"
                if [[ "$image" == ${REGISTRY}/* && "$image" != *\$* ]]; then
                    if [[ "${image##*/}" != *:* ]]; then
                        image="${image}:latest"
                    fi
                    svc_image="$image"
                fi
            fi
        done < "$file"
        if [[ "$svc_has_build" == true && -n "$svc_image" ]]; then
            printf '%s\n' "$svc_image"
        fi
    done
}

mapfile -t IMAGES < <(collect_built_images | sort -u)

if [[ ${#IMAGES[@]} -eq 0 ]]; then
    echo "ERROR: no built ${REGISTRY} images found in docker-compose-include.yml files." >&2
    exit 1
fi

# A filter matches a short name, name:tag, or the full registry reference.
image_matches() {
    local image="$1"
    local filter="$2"
    local short="${image#"${REGISTRY}/"}"
    local name="${short%%:*}"
    [[ "$filter" == "$image" || "$filter" == "$short" || "$filter" == "$name" || "$filter" == "${REGISTRY}/${name}" ]]
}

if [[ ${#FILTERS[@]} -gt 0 ]]; then
    SELECTED=()
    UNMATCHED=()
    for filter in "${FILTERS[@]}"; do
        matched=false
        for image in "${IMAGES[@]}"; do
            if image_matches "$image" "$filter"; then
                already=false
                for existing in "${SELECTED[@]+"${SELECTED[@]}"}"; do
                    if [[ "$existing" == "$image" ]]; then
                        already=true
                        break
                    fi
                done
                if [[ "$already" == false ]]; then
                    SELECTED+=("$image")
                fi
                matched=true
            fi
        done
        if [[ "$matched" == false ]]; then
            UNMATCHED+=("$filter")
        fi
    done
    if [[ ${#UNMATCHED[@]} -gt 0 ]]; then
        echo "ERROR: no built image matches: ${UNMATCHED[*]}" >&2
        echo "Known images:" >&2
        printf '  %s\n' "${IMAGES[@]#"${REGISTRY}/"}" >&2
        exit 1
    fi
    IMAGES=("${SELECTED[@]}")
fi

echo "=== OPE Server: Push built images ==="
echo "  Registry: ${REGISTRY}"
if [[ ${#FILTERS[@]} -gt 0 ]]; then
    echo "  Only:     ${FILTERS[*]}"
fi
echo "  Dry run:  ${DRY_RUN}"
echo ""

PUSHED=()
SKIPPED=()
FAILED=()

for image in "${IMAGES[@]}"; do
    echo "==> ${image}"
    if ! docker image inspect "$image" >/dev/null 2>&1; then
        echo "    skip  not present locally (enable it in config.yml, then ./scripts/rebuild.sh && docker compose build)"
        SKIPPED+=("$image")
        echo ""
        continue
    fi

    if [[ "$DRY_RUN" == true ]]; then
        echo "    [dry-run] docker push ${image}"
        PUSHED+=("$image")
    elif docker push "$image"; then
        PUSHED+=("$image")
    else
        echo "    [FAILED] push"
        FAILED+=("$image")
    fi
    echo ""
done

print_group() {
    local label="$1"
    shift
    echo "  ${label} ($#):"
    if [[ $# -eq 0 ]]; then
        echo "    (none)"
    else
        printf '    %s\n' "${@#"${REGISTRY}/"}"
    fi
}

echo "=== Summary ==="
if [[ "$DRY_RUN" == true ]]; then
    print_group "Would push" "${PUSHED[@]}"
else
    print_group "Pushed" "${PUSHED[@]}"
fi
print_group "Skipped, not built locally" "${SKIPPED[@]}"
if [[ ${#FAILED[@]} -gt 0 ]]; then
    print_group "Failed" "${FAILED[@]}"
    echo ""
    echo "If the errors say unauthorized or denied, log in with a token that has write:packages:" >&2
    echo '  echo "$GHCR_TOKEN" | docker login ghcr.io -u USERNAME --password-stdin' >&2
    exit 1
fi
if [[ "$DRY_RUN" == true ]]; then
    echo "  (dry-run mode — no images were pushed)"
fi
