#!/usr/bin/env bash
# ==============================================================================
# docker-build-ubuntu.sh
# PentOS Ubuntu 24.04 LTS Golden Master Container Build & Verification Pipeline
#
# Single-approval, all-in-one build and automated acceptance test runner.
# Builds the Ubuntu 24.04 LTS Desktop/CLI golden container with APT/DEB tooling.
# ==============================================================================

set -euo pipefail

# ------------------------------------------------------------------------------
# Formatting & Colors
# ------------------------------------------------------------------------------
if [[ -t 1 ]] && command -v tput >/dev/null 2>&1 && tput colors >/dev/null 2>&1; then
    GREEN="$(tput setaf 2 2>/dev/null || true)"
    RED="$(tput setaf 1 2>/dev/null || true)"
    YELLOW="$(tput setaf 3 2>/dev/null || true)"
    BLUE="$(tput setaf 4 2>/dev/null || true)"
    BOLD="$(tput bold 2>/dev/null || true)"
    RESET="$(tput sgr0 2>/dev/null || true)"
else
    GREEN=""
    RED=""
    YELLOW=""
    BLUE=""
    BOLD=""
    RESET=""
fi

log_info() {
    echo -e "${BLUE}${BOLD}[INFO]${RESET} $*"
}

log_success() {
    echo -e "${GREEN}${BOLD}[SUCCESS]${RESET} $*"
}

log_warn() {
    echo -e "${YELLOW}${BOLD}[WARN]${RESET} $*"
}

log_error() {
    echo -e "${RED}${BOLD}[ERROR]${RESET} $*" >&2
}

# ------------------------------------------------------------------------------
# Configuration & Defaults
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="${SCRIPT_DIR}"
PENTOS_VERSION="$(tr -d '[:space:]' < "${PROJECT_ROOT}/VERSION.txt" 2>/dev/null || echo "v0.1.0")"
IMAGE_TAG="pentos-ubuntu:${PENTOS_VERSION}"
DOCKERFILE="${PROJECT_ROOT}/Dockerfile.ubuntu2404"
RUN_TESTS=1
NO_CACHE=0
QUIET=0

show_help() {
    cat << EOF
${BOLD}Usage:${RESET} $0 [OPTIONS]

${BOLD}Description:${RESET}
  Builds the PentOS Ubuntu 24.04 LTS Golden Image container and optionally executes
  the full in-container automated verification test suites (Pytest + Bats).
  Designed for one-click/single-approval execution.

${BOLD}Options:${RESET}
  -t, --tag <tag>        Specify container image tag (default: pentos-ubuntu:latest)
  -f, --file <file>      Specify Dockerfile path (default: Dockerfile.ubuntu2404)
      --no-cache         Do not use Docker layer cache when building
      --skip-test        Skip in-container test verification after build
      --test             Explicitly execute in-container tests (enabled by default)
  -q, --quiet            Suppress detailed build progress output
  -h, --help             Show this help message and exit

${BOLD}Examples:${RESET}
  ./docker-build-ubuntu.sh
  ./docker-build-ubuntu.sh --tag pentos-ubuntu:24.04-rc1
  ./docker-build-ubuntu.sh --no-cache --skip-test
EOF
}

# ------------------------------------------------------------------------------
# CLI Argument Parsing
# ------------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--tag)
            if [[ -z "${2:-}" ]]; then
                log_error "Option '$1' requires an argument."
                exit 1
            fi
            IMAGE_TAG="$2"
            shift 2
            ;;
        -f|--file)
            if [[ -z "${2:-}" ]]; then
                log_error "Option '$1' requires an argument."
                exit 1
            fi
            DOCKERFILE="$2"
            shift 2
            ;;
        --no-cache)
            NO_CACHE=1
            shift
            ;;
        --skip-test)
            RUN_TESTS=0
            shift
            ;;
        --test)
            RUN_TESTS=1
            shift
            ;;
        -q|--quiet)
            QUIET=1
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
done

# ------------------------------------------------------------------------------
# Pre-Flight Checks
# ------------------------------------------------------------------------------
echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Golden Image Container Build Pipeline"
echo "======================================================================"
log_info "Target Image Tag : ${BOLD}${IMAGE_TAG}${RESET}"
log_info "Dockerfile       : ${DOCKERFILE}"
log_info "Project Directory: ${PROJECT_ROOT}"

if ! command -v docker >/dev/null 2>&1; then
    log_error "Docker CLI is not installed or not available in PATH."
    exit 1
fi

if ! docker info >/dev/null 2>&1; then
    log_error "Docker daemon is not running or current user lacks docker socket permissions."
    exit 1
fi

REQUIRED_FILES=(
    "${DOCKERFILE}"
    "${PROJECT_ROOT}/entrypoint-ubuntu.sh"
    "${PROJECT_ROOT}/TOOL_APPROVALS.csv"
    "${PROJECT_ROOT}/test/run_tests.sh"
)

for file in "${REQUIRED_FILES[@]}"; do
    if [[ ! -f "$file" ]]; then
        log_error "Missing required build asset: $file"
        exit 1
    fi
done

chmod +x "${PROJECT_ROOT}/entrypoint-ubuntu.sh" "${PROJECT_ROOT}/test/run_tests.sh" 2>/dev/null || true

# ------------------------------------------------------------------------------
# Docker Build Execution
# ------------------------------------------------------------------------------
BUILD_START_TIME=$(date +%s)

BUILD_CMD=("docker" "build" "-f" "${DOCKERFILE}" "--build-arg" "PENTOS_VERSION=${PENTOS_VERSION}" "-t" "${IMAGE_TAG}" "-t" "pentos-ubuntu:latest")

if [[ ${NO_CACHE} -eq 1 ]]; then
    BUILD_CMD+=("--no-cache")
    log_info "Cache usage      : Disabled (--no-cache)"
else
    log_info "Cache usage      : Enabled (Docker layer caching active)"
fi

if [[ ${QUIET} -eq 1 ]]; then
    BUILD_CMD+=("-q")
fi

BUILD_CMD+=("${PROJECT_ROOT}")

log_info "Starting Ubuntu 24.04 Docker build process..."
echo "----------------------------------------------------------------------"

if "${BUILD_CMD[@]}"; then
    BUILD_END_TIME=$(date +%s)
    BUILD_DURATION=$((BUILD_END_TIME - BUILD_START_TIME))
    echo "----------------------------------------------------------------------"
    log_success "Ubuntu 24.04 Docker image successfully built in ${BUILD_DURATION}s"
else
    log_error "Docker build failed!"
    exit 1
fi

# ------------------------------------------------------------------------------
# Automated In-Container Verification (Pytest + Bats)
# ------------------------------------------------------------------------------
TEST_DURATION=0
if [[ ${RUN_TESTS} -eq 1 ]]; then
    echo "======================================================================"
    echo "==> [PentOS Ubuntu 24.04] Running Automated In-Container Test Suites"
    echo "======================================================================"
    log_info "Launching verification suite inside '${IMAGE_TAG}'..."

    TEST_START_TIME=$(date +%s)
    if docker run --rm -e TERM="${TERM:-xterm}" "${IMAGE_TAG}" /opt/pentos/test/run_tests.sh; then
        TEST_END_TIME=$(date +%s)
        TEST_DURATION=$((TEST_END_TIME - TEST_START_TIME))
        log_success "All in-container test suites passed in ${TEST_DURATION}s!"
    else
        log_error "In-container test suite failed!"
        exit 1
    fi
else
    log_warn "In-container verification tests skipped (--skip-test specified)."
fi

# ------------------------------------------------------------------------------
# Final Image Summary & Quickstart
# ------------------------------------------------------------------------------
IMAGE_ID=$(docker inspect --format='{{.Id}}' "${IMAGE_TAG}" 2>/dev/null || echo "unknown")
IMAGE_SIZE=$(docker inspect --format='{{.Size}}' "${IMAGE_TAG}" 2>/dev/null | awk '{printf "%.2f GB", $1/1024/1024/1024}' 2>/dev/null || echo "unknown")

echo "======================================================================"
echo -e "${GREEN}${BOLD}==> PentOS Ubuntu 24.04 Container Build Complete!${RESET}"
echo "======================================================================"
echo "  • Image Tag       : ${IMAGE_TAG}"
echo "  • Image ID        : ${IMAGE_ID}"
echo "  • Image Size      : ${IMAGE_SIZE}"
echo "  • Build Time      : ${BUILD_DURATION}s"
if [[ ${RUN_TESTS} -eq 1 ]]; then
    echo "  • Test Time       : ${TEST_DURATION}s"
    echo "  • Test Status     : ${GREEN}PASSED (0 failures)${RESET}"
fi
echo ""
echo -e "${BOLD}Quickstart Commands:${RESET}"
echo "  1. Interactive Shell (Docker):"
echo "     docker run --rm -it --net=host --cap-add=NET_RAW --cap-add=NET_ADMIN --cap-add=SYS_PTRACE ${IMAGE_TAG}"
echo ""
echo "  2. Orchestrated Session (Docker Compose):"
echo "     docker compose -f docker-compose.ubuntu.yml run --rm pentos-ubuntu"
echo ""
echo "  3. Re-run In-Container Tests:"
echo "     docker run --rm -e TERM=xterm ${IMAGE_TAG} /opt/pentos/test/run_tests.sh"
echo "======================================================================"

exit 0
