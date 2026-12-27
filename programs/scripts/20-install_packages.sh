#! /usr/bin/env bash

set -eE -u -o pipefail
shopt -s inherit_errexit

SCRIPT_DIR=$(realpath -eL "$(dirname "${BASH_SOURCE[0]}")")

# shellcheck source=00-env.sh
source "${SCRIPT_DIR}/00-env.sh"

require_run_as_root

# cSpell: disable
PACKAGES=(
  # ? theme & icons
  adwaita-icon-theme # icon theme
  # ? fonts
  fonts-font-awesome # Font Awesome
  fonts-ubuntu       # default Ubuntu (Sans) font
  # ? graphics
  mesa-vulkan-drivers # Vulkan (graphics API) drivers by MESA
  libvulkan1          # Vulkan loader
  vulkan-tools        # utilities for Vulkan
  # ? miscellaneous
  dex           # desktop-file application launcher
  git           # version control system
  jq            # JSON processor (used by Sway key bindings)
  libinput-bin  # udev rules and helpers for libinput
  libnotify-bin # notify-send (used for battery notifications)
  rtkit         # userland real-time scheduling
  wl-clipboard  # clipboard access on Wayland (used for screenshots)
  # wdisplays              # arrange displays on Wayland
  xdg-utils # common XDG utilities
)
# cSpell: enable

log_info 'Installing packages'
apt-get install --yes --no-install-recommends "${PACKAGES[@]}"
