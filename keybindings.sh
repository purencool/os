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
    <keybind key="W-k"><action name="Execute" command="labwc-keybindings" /></keybind>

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

  </keyboard>
</labwc_config>
EOF

# Create the labwc-keybindings command
KB_SCRIPT="${ADMIN_HOME}/.local/bin/oskb"
install -d -m 0755 "${ADMIN_HOME}/.local/bin"

if [[ -f "${RC}" ]]; then
  # Extract keybinds from rc.xml, format as a readable list
  BINDINGS=$(awk '
    /<keybind key=/ {
      match($0, /key="([^"]+)"/, k)
      match($0, /command="([^"]+)"/, c)
      match($0, /action name="([^"]+)"/, a)
      if (k[1] != "") {
        cmd = (c[1] != "") ? c[1] : a[1]
        printf "  %-18s → %s\n", k[1], cmd
      }
    }
  ' "${RC}")
else
  BINDINGS="  (rc.xml not found — run keybindings.sh first)"
fi

cat > "${KB_SCRIPT}" <<KEYBINDINGS
#!/usr/bin/env bash
# Print all labwc keybindings to terminal
echo "=== Labwc Keybindings ==="
echo ""
${BINDINGS}
echo ""
echo "  W = Super (Windows) key"
echo "  S = Shift key"
echo "  A = Alt key"
echo ""
echo "=== Kitty Terminal Shortcuts ==="
echo ""
echo "  Ctrl+Shift+T       → New tab"
echo "  Ctrl+Shift+Tab     → Next tab"
echo "  Ctrl+Shift+ShiftTab → Previous tab"
echo "  Ctrl+W             → Close tab"
echo "  Ctrl+PageUp/PageDown → Switch tabs"
echo ""
echo "=== Quick Reference ==="
echo ""
echo "  W-space            → Fuzzel launcher"
echo "  W-Return           → Kitty terminal"
echo "  W-e                → File manager"
echo "  W-b                → Firefox"
echo "  W-q                → Close window"
echo "  W-S-r              → Reload config"
echo "  W-S-q              → Exit session"
KEYBINDINGS

chmod +x "${KB_SCRIPT}"

echo "Keybindings written to ${RC}"
echo "Keybinding list command created: ${KB_SCRIPT}"
echo "Run 'oskb' to print the list."
echo "Press W-S-r in labwc to apply keybinds."
