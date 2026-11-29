#!/usr/bin/env bash
set -euo pipefail

# Run as your personal user (not root)
if [[ "${EUID}" -eq 0 ]]; then
  echo "Error: Run this as your personal user, not root." >&2
  exit 1
fi

ADMIN_USER="$(whoami)"
ADMIN_HOME="$(getent passwd "${ADMIN_USER}" | cut -d: -f6)"
LABWC_DIR="${ADMIN_HOME}/.config/labwc"
RC="${LABWC_DIR}/rc.xml"

install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${LABWC_DIR}"

# Preserve an existing <theme> block if rc.xml already exists
THEME_BLOCK=''
if [[ -f "${RC}" ]]; then
  THEME_BLOCK="$(sed -n '/<theme>/,/<\/theme>/p' "${RC}" || true)"
fi

cat <<EOF > "${RC}"
<?xml version="1.0"?>
<labwc_config>
  <core>
    <decoration>server</decoration>
  </core>
${THEME_BLOCK}
  <desktops number="4" />
  <keyboard>
    <default />

    <!-- Applications -->
    <keybind key="W-Return"><action name="Execute" command="kitty" /></keybind>
    <keybind key="W-space"><action name="Execute" command="fuzzel" /></keybind>
    <keybind key="W-e"><action name="Execute" command="pcmanfm" /></keybind>
    <keybind key="W-b"><action name="Execute" command="firefox-esr" /></keybind>

    <!-- Window management -->
    <keybind key="W-q"><action name="Close" /></keybind>
    <keybind key="W-m"><action name="ToggleMaximize" /></keybind>
    <keybind key="W-f"><action name="ToggleFullscreen" /></keybind>
    <keybind key="A-Tab"><action name="NextWindow" /></keybind>

    <!-- Snapping -->
    <keybind key="W-Left"><action name="SnapToEdge" direction="left" /></keybind>
    <keybind key="W-Right"><action name="SnapToEdge" direction="right" /></keybind>
    <keybind key="W-Up"><action name="SnapToEdge" direction="up" /></keybind>
    <keybind key="W-Down"><action name="SnapToEdge" direction="down" /></keybind>

    <!-- Workspaces -->
    <keybind key="W-1"><action name="GoToDesktop" to="1" /></keybind>
    <keybind key="W-2"><action name="GoToDesktop" to="2" /></keybind>
    <keybind key="W-3"><action name="GoToDesktop" to="3" /></keybind>
    <keybind key="W-4"><action name="GoToDesktop" to="4" /></keybind>
    <keybind key="W-S-1"><action name="SendToDesktop" to="1" /></keybind>
    <keybind key="W-S-2"><action name="SendToDesktop" to="2" /></keybind>
    <keybind key="W-S-3"><action name="SendToDesktop" to="3" /></keybind>
    <keybind key="W-S-4"><action name="SendToDesktop" to="4" /></keybind>

    <!-- Screenshots (grim + slurp, install with: apt install grim slurp) -->
    <keybind key="Print"><action name="Execute" command="grim \"\$HOME/Pictures/screenshot-\$(date +%F-%H%M%S).png\"" /></keybind>
    <keybind key="S-Print"><action name="Execute" command="slurp | grim -g - \"\$HOME/Pictures/screenshot-\$(date +%F-%H%M%S).png\"" /></keybind>

    <!-- Session control -->
    <keybind key="W-S-l"><action name="Execute" command="loginctl lock-session" /></keybind>
    <keybind key="W-S-r"><action name="Reconfigure" /></keybind>
    <keybind key="W-S-q"><action name="Exit" prompt="yes" /></keybind>

    <!-- Kitty terminal -->
    <keybind key="W-Return"><action name="Execute" command="kitty" /></keybind>
    <keybind key="W-T"><action name="Execute" command="kitty --title='new-tab' &" /></keybind>
    <keybind key="W-Shift-T"><action name="Execute" command="kitty @ new-tab" /></keybind>
    <keybind key="W-Tab"><action name="Execute" command="kitty @ next-tab" /></keybind>
    <keybind key="W-Shift-Tab"><action name="Execute" command="kitty @ prev-tab" /></keybind>
    <keybind key="W-2"><action name="Execute" command="kitty @ new-window" /></keybind>


  </keyboard>
</labwc_config>
EOF

echo "Keybindings written to ${RC}"
echo "Press W-S-r in labwc to apply immediately."
