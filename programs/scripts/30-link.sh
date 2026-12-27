#! /usr/bin/env bash

set -eE -u -o pipefail
shopt -s inherit_errexit

SCRIPT_DIR=$(realpath -eL "$(dirname "${BASH_SOURCE[0]}")")

# shellcheck source=00-env.sh
source "${SCRIPT_DIR}/00-env.sh"

require_run_as_root

log_info 'Linking files into /usr/local/'
# `lib/udev` is left out on purpose: udev evaluates rules and runs their helpers as
# root, but `${OUT_DIR}` is writable by the user. The host's packages provide both.
while read -r FILE; do
  LINK_NAME=/usr/local/${FILE#"${OUT_DIR}/"}
  mkdir -p "$(dirname "${LINK_NAME}")"
  if [[ ${FILE} == *'/libexec/glycin-loaders/'* ]]; then
    # glycin runs these loaders inside a `bwrap --unshare-all` sandbox that only
    # binds `/usr`; a symlink into `${OUT_DIR}` is unresolvable there, so the
    # loaders must exist as real files under `/usr/local`.
    cp --force --dereference "${FILE}" "${LINK_NAME}"
  else
    ln --symbolic --no-dereference --force \
      "${FILE}" "${LINK_NAME}"
  fi
done < <(command find "${OUT_DIR}/"{bin,etc,lib/{systemd/user,x86_64-linux-gnu/{spa-0.2,pipewire-0.3,wireplumber-0.5}},libexec,man,share/{alsa-card-profile,applications,bash-completion,dbus-1,glib-2.0,glycin-loaders,gnome-shell,icons,libinput,man,metainfo,pipewire,rofi,spa-0.2,wayland*,wireplumber,xdg-desktop-portal}} -xtype f)

log_info 'Installing PAM module for gnome-keyring'
# PAM only searches its own module directory, and the module runs as root, so
# it must be a root-owned copy rather than a symlink into `${OUT_DIR}`.
install -o root -g root -m 0644 \
  "${OUT_DIR}/lib/x86_64-linux-gnu/security/pam_gnome_keyring.so" \
  /usr/lib/x86_64-linux-gnu/security/pam_gnome_keyring.so

log_info 'Removing superfluous files'
# earlier versions of this script linked the udev rules
[[ ! -d /usr/local/lib/udev ]] || find /usr/local/lib/udev -type l -lname "${OUT_DIR}/*" -delete
rm -f /usr/local/share/wayland-sessions/sway.desktop
