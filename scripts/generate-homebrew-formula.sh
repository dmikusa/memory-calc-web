#!/usr/bin/env bash

set -eu
set -o pipefail

ROOT_DIR="$(cd "$(dirname "${0}")/.." && pwd)"
readonly ROOT_DIR
BUILD_DIR="${ROOT_DIR}/build"
readonly BUILD_DIR
readonly BINARY="memory-calc-web"
readonly REPO="dmikusa/memory-calc-web"

function main {
  local version=""

  while [[ "${#}" != 0 ]]; do
    case "${1}" in
      --version|-v)
        version="${2}"
        shift 2
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      "")
        shift 1
        ;;
      *)
        error "unknown argument \"${1}\""
        ;;
    esac
  done

  if [[ -z "${version}" ]]; then
    usage
    echo
    error "--version is required"
  fi

  local checksums="${BUILD_DIR}/${BINARY}_${version}_checksums.txt"
  if [[ ! -f "${checksums}" ]]; then
    error "checksum file not found: ${checksums}"
  fi

  local darwin_amd64 darwin_arm64 linux_amd64 linux_arm64
  darwin_amd64="$(sha "${checksums}" "${BINARY}_${version}_darwin_amd64.tar.gz")"
  darwin_arm64="$(sha "${checksums}" "${BINARY}_${version}_darwin_arm64.tar.gz")"
  linux_amd64="$(sha "${checksums}" "${BINARY}_${version}_linux_amd64.tar.gz")"
  linux_arm64="$(sha "${checksums}" "${BINARY}_${version}_linux_arm64.tar.gz")"

  cat > "${BUILD_DIR}/${BINARY}.rb" <<EOF
class MemoryCalcWeb < Formula
  desc "Local web UI for exploring the Paketo JVM memory calculator"
  homepage "https://github.com/${REPO}"
  version "${version}"
  license "Apache-2.0"

  on_macos do
    if Hardware::CPU.arm?
      url "https://github.com/${REPO}/releases/download/v#{version}/${BINARY}_#{version}_darwin_arm64.tar.gz"
      sha256 "${darwin_arm64}"
    end
    if Hardware::CPU.intel?
      url "https://github.com/${REPO}/releases/download/v#{version}/${BINARY}_#{version}_darwin_amd64.tar.gz"
      sha256 "${darwin_amd64}"
    end
  end

  on_linux do
    if Hardware::CPU.arm?
      url "https://github.com/${REPO}/releases/download/v#{version}/${BINARY}_#{version}_linux_arm64.tar.gz"
      sha256 "${linux_arm64}"
    end
    if Hardware::CPU.intel?
      url "https://github.com/${REPO}/releases/download/v#{version}/${BINARY}_#{version}_linux_amd64.tar.gz"
      sha256 "${linux_amd64}"
    end
  end

  def install
    bin.install "${BINARY}"
  end

  test do
    assert_match "Usage of", shell_output("#{bin}/${BINARY} -h 2>&1")
  end
end
EOF

  success "** Generated ${BUILD_DIR}/${BINARY}.rb **"
}

function usage {
  cat <<-USAGE
generate-homebrew-formula.sh --version <version>

Generates ${BINARY}.rb in ${BUILD_DIR} using checksums produced by package.sh.
USAGE
}

function sha {
  local checksums="${1}"
  local filename="${2}"
  local value

  value="$(awk -v target="${filename}" '{name=$2; sub(/^\*/, "", name); if (name == target) {print $1; exit}}' "${checksums}")"
  if [[ -z "${value}" ]]; then
    error "missing checksum for ${filename} in ${checksums}"
  fi

  printf '%s' "${value}"
}

function error {
  echo -e "\033[0;31m${1}\033[0;39m" >&2
  exit 1
}

function success {
  echo -e "\033[0;32m${1}\033[0;39m" >&2
}

main "${@:-}"
