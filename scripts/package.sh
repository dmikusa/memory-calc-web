#!/usr/bin/env bash

set -eu
set -o pipefail

ROOT_DIR="$(cd "$(dirname "${0}")/.." && pwd)"
readonly ROOT_DIR
BUILD_DIR="${ROOT_DIR}/build"
readonly BUILD_DIR
readonly BINARY="memory-calc-web"

function main {
  local version
  local platforms=()

  while [[ "${#}" != 0 ]]; do
    case "${1}" in
      --version|-v)
        version="${2}"
        shift 2
        ;;

      --platform|-p)
        platforms+=("${2}")
        shift 2
        ;;

      --help|-h)
        shift 1
        usage
        exit 0
        ;;

      "")
        shift 1
        ;;

      *)
        error "unknown argument \"${1}\""
    esac
  done

  if [[ -z "${version:-}" ]]; then
    usage
    echo
    error "--version is required"
  fi

  if [[ "${#platforms[@]}" -eq 0 ]]; then
    platforms=(
      "darwin/amd64"
      "darwin/arm64"
      "linux/amd64"
      "linux/arm64"
      "windows/amd64"
      "windows/arm64"
    )
  fi

  validate::platforms "${platforms[@]}"
  repo::prepare
  build::archives "${version}" "${platforms[@]}"
  checksums::write "${version}"
}

function usage() {
  cat <<-USAGE
package.sh --version <version> [OPTIONS]

Builds ${BINARY} and packages the binaries into release archives.

OPTIONS
  --help                  -h                  prints the command usage
  --version <version>     -v <version>        specifies the version number to include in the archive names
  --platform <os>/<arch>  -p <os>/<arch>      build only this GOOS/GOARCH (e.g. linux/amd64). May be repeated.
                                              If omitted, builds darwin, linux, and windows for amd64 and arm64.
USAGE
}

function error() {
  echo -e "\033[0;31m${1}\033[0;39m" >&2
  exit 1
}

function info() {
  echo -e "${1}" >&2
}

function title() {
  echo -e "\n\033[0;34m${1}\033[0;39m" >&2
}

function success() {
  echo -e "\033[0;32m${1}\033[0;39m" >&2
}

function validate::platforms() {
  local platform os arch

  for platform in "$@"; do
    if [[ "${platform}" != */* ]] || [[ "${platform}" == */*/* ]]; then
      error "invalid platform \"${platform}\" (expected OS/ARCH with a single slash, e.g. linux/amd64)"
    fi

    os="${platform%%/*}"
    arch="${platform##*/}"

    case "${os}" in
      darwin|linux|windows) ;;
      *)
        error "invalid OS \"${os}\" in \"${platform}\" (supported: darwin, linux, windows)"
        ;;
    esac

    case "${arch}" in
      amd64|arm64) ;;
      *)
        error "invalid ARCH \"${arch}\" in \"${platform}\" (supported: amd64, arm64)"
        ;;
    esac
  done
}

function repo::prepare() {
  title "Preparing repo..."

  rm -rf "${BUILD_DIR}"
  mkdir -p "${BUILD_DIR}"
}

function build::archives() {
  local version
  version="${1}"
  shift

  local platforms=("$@")
  local platform os arch binary name archive
  local work_dir staging_dir

  work_dir="$(mktemp -d)"
  trap 'rm -rf "${work_dir:-}"' EXIT

  for platform in "${platforms[@]}"; do
    os="${platform%%/*}"
    arch="${platform##*/}"
    binary="${BINARY}"
    if [[ "${os}" == "windows" ]]; then
      binary="${binary}.exe"
    fi

    info "Building ${BINARY} for ${os}/${arch}"

    (
      cd "${ROOT_DIR}"
      GOOS="${os}" \
      GOARCH="${arch}" \
      CGO_ENABLED=0 \
        go build -trimpath -ldflags "-s -w" -o "${work_dir}/${binary}" .
    )

    staging_dir="${work_dir}/${os}-${arch}"
    mkdir -p "${staging_dir}"
    cp "${ROOT_DIR}/README.md" "${work_dir}/${binary}" "${staging_dir}/"

    name="${BINARY}_${version}_${os}_${arch}.tar.gz"
    archive="${BUILD_DIR}/${name}"

    if [[ "${os}" == "windows" ]]; then
      name="${BINARY}_${version}_${os}_${arch}.zip"
      archive="${BUILD_DIR}/${name}"
      (
        cd "${staging_dir}"
        zip -q "${archive}" README.md "${binary}"
      )
    else
      (
        cd "${staging_dir}"
        tar -czf "${archive}" README.md "${binary}"
      )
    fi

    info "Packaged ${name}"
  done

  rm -rf "${work_dir}"
  trap - EXIT
}

function checksums::write() {
  local version
  version="${1}"

  title "Writing checksums..."

  (
    cd "${BUILD_DIR}"

    local archives=()
    for archive in "${BINARY}_"*.tar.gz "${BINARY}_"*.zip; do
      if [[ -f "${archive}" ]]; then
        archives+=("${archive}")
      fi
    done

    if command -v sha256sum > /dev/null 2>&1; then
      sha256sum "${archives[@]}" > "${BINARY}_${version}_checksums.txt"
    else
      shasum -a 256 "${archives[@]}" > "${BINARY}_${version}_checksums.txt"
    fi
  )

  success "** Package Succeeded **"
}

main "${@:-}"
