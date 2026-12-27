#! /usr/bin/env bash

set -u -o pipefail
shopt -s inherit_errexit

SCRIPT_DIR=$(realpath -eL "$(dirname "${BASH_SOURCE[0]}")")

# shellcheck source=00-env.sh
source "${SCRIPT_DIR}/00-env.sh"

# ! The order and the exact commands that we use to patch the shared
#   objects and executables is very important.

require_run_as_user
require_command lief-patchelf

FAILURES=0

function patch_file() {
  lief-patchelf "${@}" && return 0
  log_warn "Patching failed: lief-patchelf ${*}"
  FAILURES=$((FAILURES + 1))
}

log_info "Deleting empty directories in '${OUT_DIR}'"
find "${OUT_DIR}" -type d -empty -delete
find "${OUT_DIR}" -type d -empty -delete
find "${OUT_DIR}" -type d -empty -delete

log_info "Patching files in '${OUT_DIR}'"
while read -r SHARED_OBJECT; do
  [[ ${SHARED_OBJECT} == *.socket ]] && continue
  [[ ${SHARED_OBJECT} == *ld-linux-x86-64.so.2 ]] && continue
  # lief-patchelf (0.17.0) corrupts the GNU hash table of libicui18n, so none
  # of its symbols resolve; executables' RPATHs still cover its dependencies.
  [[ ${SHARED_OBJECT} == */libicui18n.so* ]] && continue
  patch_file --remove-rpath "${SHARED_OBJECT}"
  patch_file --set-rpath "${OUT_DIR}/lib/x86_64-linux-gnu" "${SHARED_OBJECT}"
  patch_file --force-rpath "${SHARED_OBJECT}"
done < <(command find "${OUT_DIR}/lib/" -type f -name '*.so*')

while read -r EXECUTABLE; do
  # glycin loaders are executed inside a `bwrap --unshare-all` sandbox that only
  # binds `/usr`; rewriting their interpreter/RPATH into `${OUT_DIR}` (outside the
  # sandbox) makes them un-runnable, so they must keep the stock system values.
  [[ ${EXECUTABLE} == *'/libexec/glycin-loaders/'* ]] && continue

  [[ $(file --mime-type --brief "${EXECUTABLE}") == *executable* ]] || continue

  patch_file --remove-rpath "${EXECUTABLE}"
  patch_file --set-rpath "${OUT_DIR}/lib/x86_64-linux-gnu" "${EXECUTABLE}"
  patch_file --set-interpreter "${OUT_DIR}/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2" "${EXECUTABLE}"
  patch_file --force-rpath "${EXECUTABLE}"
done < <(command find "${OUT_DIR}" -type f -executable)

if [[ ${FAILURES} -gt 0 ]]; then
  log_error "${FAILURES} patch command(s) failed"
  exit 1
fi
