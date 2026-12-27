#! /usr/bin/env bash

set -eE -u -o pipefail
shopt -s inherit_errexit

SCRIPT_DIR=$(realpath -eL "$(dirname "${BASH_SOURCE[0]}")")

# shellcheck source=00-env.sh
source "${SCRIPT_DIR}/00-env.sh"

require_run_as_root

readonly NERD_FONT_VERSION='v3.5.1'

function download_extract_place() {
  local FONT_NAME=${1:?Font name required}
  local CHECKSUM=${2:?SHA256 checksum of the archive required}

  local URI="https://github.com/ryanoasis/nerd-fonts/releases/download/${NERD_FONT_VERSION}/${FONT_NAME}.tar.xz"
  local TARGET_DIR="/usr/local/share/fonts/${FONT_NAME}-Nerd-Font"

  curl -sSfL -o "${ARCHIVE}" "${URI}"
  sha256sum --check --quiet <<<"${CHECKSUM}  ${ARCHIVE}"

  rm -rf "${TARGET_DIR}"
  mkdir -p "${TARGET_DIR}"
  tar xJf "${ARCHIVE}" -C "${TARGET_DIR}"
  chown -R root:root "${TARGET_DIR}"
}

ARCHIVE=$(mktemp)
readonly ARCHIVE

# checksums: https://github.com/ryanoasis/nerd-fonts/releases/download/<VERSION>/SHA-256.txt
log_info 'Installing fonts'
download_extract_place 'FiraCode' 68e3bd6164864b8b514605bc34e3a87ac401c8c48682fcce6478c70263340207
download_extract_place 'JetBrainsMono' 04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf
download_extract_place 'UbuntuSans' abcbf48bb68e2dd09d43dc0ea04f6878cc8ee46334a9f9ce52b51e06f31aa0d0

# we update the font cache and try again if the first time failed
log_info 'Updating font cache'
fc-cache -f &>/dev/null || fc-cache -f

rm -f "${ARCHIVE}"
