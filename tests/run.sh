#! /usr/bin/env bash

# Tests the scripts with non-trivial logic. External commands are replaced
# by stubs, and everything happens in a temporary directory.

set -eE -u -o pipefail
shopt -s inherit_errexit

ROOT_DIR=$(realpath -eL "$(dirname "${BASH_SOURCE[0]}")/..")
TEST_DIR=$(mktemp --directory)
readonly ROOT_DIR TEST_DIR
trap 'rm -rf "${TEST_DIR}"' EXIT

readonly STUBS=${TEST_DIR}/stubs CALLS=${TEST_DIR}/calls
export HOME=${TEST_DIR}/home XDG_RUNTIME_DIR=${TEST_DIR}/runtime CALLS
unset XDG_CONFIG_HOME XDG_DATA_HOME
export PATH="${STUBS}:${ROOT_DIR}/programs/commands:${ROOT_DIR}/data/home/.local/bin:${PATH}"
mkdir --parents "${STUBS}" "${HOME}" "${XDG_RUNTIME_DIR}"

function fail() {
  printf 'FAILED: %s\n' "${*}" >&2
  exit 1
}

function assert_equal() {
  [[ ${1} == "${2}" ]] || fail "expected '${2}', got '${1}'"
}

function assert_contains() {
  grep --quiet --fixed-strings --regexp="${2}" "${1}" || fail "'${1}' does not contain '${2}'"
}

# creates a command that records its arguments and then runs the given code
function stub() {
  # shellcheck disable=SC2016 # expanded when the stub runs
  printf '#! /usr/bin/env bash\necho "%s ${*}" >>"${CALLS}"\n%s\n' "${1}" "${2:-}" >"${STUBS}/${1}"
  chmod +x "${STUBS}/${1}"
}

function commit() {
  git -C "${1}" -c user.name=test -c user.email=test@localhost \
    commit --quiet --allow-empty --message "${2}"
}

function test_git_clone() {
  local origin=${TEST_DIR}/origin/project uri
  git init --quiet --initial-branch=main "${origin}"
  commit "${origin}" first
  git -C "${origin}" tag v1
  git clone --quiet --bare "${origin}" "${TEST_DIR}/origin/project.git"
  uri=file://${TEST_DIR}/origin/project.git

  mkdir "${TEST_DIR}/src"
  cd "${TEST_DIR}/src"

  __git_clone "${uri}" __tag v1 &>/dev/null
  assert_equal "$(git -C project log --format=%s)" first

  # a revision that the existing clone does not know leads to a new clone
  commit "${origin}" second
  git -C "${origin}" tag v2
  git -C "${origin}" push --quiet "${TEST_DIR}/origin/project.git" main v2
  __git_clone "${uri}" __tag v2 &>/dev/null
  assert_equal "$(git -C project log -1 --format=%s)" second

  # `--reset` discards local changes
  echo changed >"${origin}/file"
  git -C "${origin}" add file
  commit "${origin}" third
  git -C "${origin}" push --quiet "${TEST_DIR}/origin/project.git" main
  __git_clone "${uri}" main &>/dev/null
  echo patched >project/file
  __git_clone --reset "${uri}" main &>/dev/null
  assert_equal "$(<project/file)" changed

  if __git_clone "${uri}" __commit_id abc &>/dev/null; then
    fail 'an abbreviated commit ID was accepted'
  fi
  cd "${ROOT_DIR}"
}

function test_download() {
  local source=${TEST_DIR}/source target=${TEST_DIR}/download/target checksum
  echo content >"${source}"
  checksum=$(sha256sum "${source}" | cut -d ' ' -f 1)

  __download "file://${source}" "${checksum}" "${target}"
  assert_equal "$(<"${target}")" content

  # a valid file is not downloaded again
  __download file:///does/not/exist "${checksum}" "${target}"

  if __download "file://${source}" "${checksum//[0-9]/0}" "${target}" &>/dev/null; then
    fail 'a wrong checksum was accepted'
  fi
}

function test_way_lock() {
  # the stub keeps the screen locked until the file `unlock` exists
  stub swayidle 'exec sleep 60'
  # shellcheck disable=SC2016 # expanded when the stub runs
  stub swaylock 'sleep 0.3; echo locked >>"${CALLS}"; echo >&3
    until [[ -e ${HOME}/unlock ]]; do sleep 0.1; done; echo unlocked >>"${CALLS}"'

  : >"${CALLS}"
  timeout 5 __way_lock 10 || fail '__way_lock did not return after locking'
  assert_contains "${CALLS}" 'swaylock --ready-fd 3'
  assert_equal "$(tail -n 1 "${CALLS}")" locked

  touch "${HOME}/unlock"
  sleep 0.5
  assert_equal "$(tail -n 1 "${CALLS}")" unlocked

  # swaylock fails if the screen is locked already
  stub swaylock 'exit 1'
  timeout 5 __way_lock 10 || fail '__way_lock did not return after swaylock failed'
}

function test_theme() {
  local command
  for command in awww flatpak gsettings swaymsg; do stub "${command}"; done
  stub pgrep 'exit 1'
  cp --recursive "${ROOT_DIR}/data/home/.config" "${ROOT_DIR}/data/home/.local" "${HOME}"

  : >"${CALLS}"
  theme dark &>/dev/null || fail "'theme dark' failed"
  assert_equal "$(readlink "${HOME}/.config/alacritty/theme-active.toml")" themes/evergruv_dark.toml
  assert_equal "$(readlink "${HOME}/.config/swaylock/config")" themes/evergruv_dark
  assert_equal "$(readlink "${HOME}/.config/sway/theme/wallpaper")" dark/wallpaper.svg
  assert_contains "${HOME}/.config/gtk-3.0/settings.ini" gtk-application-prefer-dark-theme=1
  assert_contains "${HOME}/.config/gtk-4.0/settings.ini" gtk-icon-theme-name=Evergruv-dark
  assert_contains "${HOME}/.config/rofi/config.rasi" themes/evergruv_dark
  assert_contains "${CALLS}" 'gsettings set org.gnome.desktop.interface color-scheme prefer-dark'

  theme --force light &>/dev/null || fail "'theme --force light' failed"
  assert_equal "$(readlink "${HOME}/.config/wleave/style.css")" themes/evergruv_light.css
  assert_contains "${HOME}/.config/gtk-3.0/settings.ini" gtk-application-prefer-dark-theme=0
  assert_contains "${HOME}/.config/xsettingsd/xsettingsd.conf" 'Net/IconThemeName "Evergruv"'

  if theme invalid &>/dev/null; then fail 'an invalid argument was accepted'; fi

  # a component that fails is reported through the exit status
  stub swaymsg 'exit 1'
  if theme dark &>/dev/null; then fail 'a failed update was not reported'; fi
}

function test_battery_notify() {
  local battery=${TEST_DIR}/battery
  mkdir "${battery}"
  export BATTERY_STATES=${TEST_DIR}/battery_states
  printf '%s\n' '10 Discharging' '9 Discharging' '5 Discharging' '4 Discharging' \
    '4 Charging' '8 Discharging' >"${BATTERY_STATES}"
  echo 11 >"${battery}/capacity"
  echo Discharging >"${battery}/status"

  stub notify-send
  # each call applies the next battery state; the script ends after the last one
  # shellcheck disable=SC2016 # expanded when the stub runs
  stub sleep 'read -r capacity status <"${BATTERY_STATES}" || exit 1
    sed --in-place 1d "${BATTERY_STATES}"
    echo "${capacity}" >"${HOME}/../battery/capacity"
    echo "${status}" >"${HOME}/../battery/status"'

  : >"${CALLS}"
  timeout 5 __battery_notify "${battery}" || :
  rm "${STUBS}/sleep"

  # once per threshold, and again after the battery was charged
  assert_equal "$(grep --only-matching '[0-9]*% remaining' "${CALLS}" | tr '\n' ' ')" \
    '10% remaining 5% remaining 8% remaining '
  assert_equal "$(grep --count --regexp='--urgency=critical' "${CALLS}")" 3
}

for TEST in test_git_clone test_download test_way_lock test_theme test_battery_notify; do
  "${TEST}"
  printf 'passed: %s\n' "${TEST}"
done
