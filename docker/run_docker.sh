#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: run_docker.sh [-bngu] [CUDA_VERSION]
  -b       Build with cache
  -n       Build without cache
  -u       Start docker compose and enter the container
  -g       Enable X11 forwarding (combine with -u)
  -c       Stop and clean up
  -h       Show this help message

CUDA_VERSION may also be set in the environment. Defaults are 13.0.3 on ARM64
and 12.8.1 on x86_64. The /data mount uses the directory from which this script
is run.
EOF
}

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
COMPOSE_FILE="${SCRIPT_DIR}/docker-compose.yml"
BUILD=false
NO_CACHE=false
COMPOSEUP=false
GUI=false

export USER_UID="$(id -u)"
export USER_GID="$(id -g)"
export USERNAME="$(id -un)"
export PWD="$(pwd -P)"

if [[ -n "${CUDA_VERSION:-}" ]]; then
    CUDA_DEFAULT="$CUDA_VERSION"
else
    DRIVER_CUDA=""
    if command -v nvidia-smi >/dev/null 2>&1; then
        DRIVER_CUDA="$(nvidia-smi 2>/dev/null | sed -nE 's/.*CUDA Version: ([0-9]+\.[0-9]+).*/\1/p' | head -n 1 || true)"
    fi
    if [[ -n "$DRIVER_CUDA" ]]; then
        # nvidia-smi reports major.minor; CUDA image tags require a patch version.
        CUDA_DEFAULT="${DRIVER_CUDA}.0"
    else
        case "$(uname -m)" in
            aarch64|arm64) CUDA_DEFAULT="13.0.3" ;;
            x86_64|amd64) CUDA_DEFAULT="12.8.0" ;;
            *)
                echo "Unsupported build host architecture: $(uname -m)" >&2
                exit 1
                ;;
        esac
    fi
fi
export CUDA_VERSION="$CUDA_DEFAULT"

while getopts "bnguch" opt; do
    case "$opt" in
        b) BUILD=true ;;
        n) BUILD=true; NO_CACHE=true ;;
        u) COMPOSEUP=true ;;
        g) GUI=true ;;
        c) docker compose -f "$COMPOSE_FILE" down --remove-orphans; exit 0 ;;
        h) usage; exit 0 ;;
        *) usage >&2; exit 1 ;;
    esac
done
shift $((OPTIND - 1))

if (($# > 1)); then
    usage >&2
    exit 2
fi
if (($# == 1)); then
    CUDA_VERSION="$1"
fi
if [[ ! "$CUDA_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid CUDA version '$CUDA_VERSION'; expected MAJOR.MINOR.PATCH." >&2
    exit 2
fi

export CUDA_VERSION

COMPOSE_ARGS=(-f "$COMPOSE_FILE")
if [[ "$GUI" == true ]]; then
    if [[ -z "${DISPLAY:-}" ]]; then
        echo "GUI mode requires DISPLAY to be set on the host." >&2
        exit 1
    fi
    export XAUTHORITY="${XAUTHORITY:-${HOME}/.Xauthority}"
    if [[ ! -r "$XAUTHORITY" ]]; then
        echo "GUI mode requires a readable Xauthority file; checked '$XAUTHORITY'." >&2
        exit 1
    fi
    COMPOSE_ARGS+=(-f "${SCRIPT_DIR}/docker-compose.gui.yml")
fi

if [[ "$BUILD" == true ]]; then
    build_args=()
    if [[ "$NO_CACHE" == true ]]; then
        build_args+=(--no-cache)
    fi
    echo "Building Docker image with CUDA ${CUDA_VERSION}..."
    DOCKER_BUILDKIT=1 docker compose "${COMPOSE_ARGS[@]}" build "${build_args[@]}"
fi

if [[ "$COMPOSEUP" == true ]]; then
    if ! docker info >/dev/null 2>&1; then
        echo "Cannot access the Docker daemon. You need administrator privileges to grant your account Docker access." >&2
        exit 1
    fi
    echo "Starting Docker container..."
    docker compose "${COMPOSE_ARGS[@]}" up -d
    docker compose "${COMPOSE_ARGS[@]}" exec lichtfeld-studio bash
fi
