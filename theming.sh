#!/usr/bin/env bash
set -euo pipefail

# Run as your personal user (not root)
if [[ "${EUID}" -eq 0 ]]; then
  echo "Error: Run this as your personal user, not root." >&2
  exit 1
fi

ADMIN_USER="$(whoami)"
ADMIN_HOME="$(getent passwd "${ADMIN_USER}" | cut -d: -f6)"

echo "[1/5] Applying SDDM dark theme..."
install -d -m 0755 /etc/sddm.conf.d
cat <<'EOF' > /etc/sddm.conf.d/10-labwc-dark.conf
[General]
DisplayServer=x11-user
Numlock=on

[Theme]
Current=maldives
CursorTheme=breeze_cursors
EnableAvatars=false
DisableAvatarsThreshold=1000

[Users]
HideUsers=root
HideShells=/sbin/nologin,/usr/sbin/nologin,/bin/false
RememberLastSession=true
RememberLastUser=true

[Wayland]
SessionDir=/usr/share/wayland-sessions
SessionCommand=/usr/share/sddm/scripts/wayland-session
SessionLogFile=.local/share/sddm/wayland-session.log
EOF
echo "  SDDM config written. Reboot to see changes."

echo "[2/5] Applying Fuzzel dark theme..."
install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
  "${ADMIN_HOME}/.config/fuzzel"
cat <<'EOF' > "${ADMIN_HOME}/.config/fuzzel/fuzzel.ini"
[main]
font=JetBrains Mono 12
terminal=foot
prompt="'>> '"
layer=overlay

[colors]
background=1e1e2ecc
text=d9e0eeff
prompt=89b4fa
placeholder=9399b2
input=d9e0ee
matched=89b4fa
selection=585b70
selection-text=89b4fa
selection-match=89b4fa
outer-border=585b70
inner-border=585b70

[window]
mode=overlay
width=500
height=0
anchor=center
padding=10,10
border-radius=8

[terminal]
command=foot --class=fuzzel
EOF
killall fuzzel 2>/dev/null || true
echo "  Fuzzel config written. Next launch will use dark theme."

echo "[3/5] Applying Waybar top panel config..."
install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
  "${ADMIN_HOME}/.config/waybar"
cat <<'EOF' > "${ADMIN_HOME}/.config/waybar/config.jsonc"
{
  "layer": "top",
  "position": "top",
  "height": 28,
  "modules-left": ["custom/apps", "custom/term", "custom/files", "custom/web", "wlr/taskbar"],
  "modules-center": ["clock"],
  "modules-right": ["battery"],
  "custom/apps": { "format": " Apps ", "tooltip": false, "on-click": "fuzzel" },
  "custom/term": { "format": " Term ", "tooltip": false, "on-click": "foot" },
  "custom/files": { "format": " Files ", "tooltip": false, "on-click": "pcmanfm" },
  "custom/web": { "format": " Web ", "tooltip": false, "on-click": "firefox-esr" },
  "wlr/taskbar": {
    "format": "{title:.24}",
    "icon-size": 0,
    "on-click": "activate",
    "on-click-middle": "close"
  },
  "battery": {
    "interval": 30,
    "format": "BAT {capacity}%",
    "format-charging": "CHG {capacity}%",
    "format-plugged": "AC {capacity}%"
  },
  "clock": { "format": "{:%a %d %b  %H:%M}" }
}
EOF
killall waybar 2>/dev/null; foot -e waybar &
echo "  Waybar config written. Panel now on top."

echo "[4/5] Applying labwc Arc-Dark theme..."
install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
  "${ADMIN_HOME}/.config/labwc"

RC="${ADMIN_HOME}/.config/labwc/rc.xml"
if [[ ! -f "${RC}" ]]; then
  echo "  rc.xml not found - run ./keybindings.sh first." >&2
else
  python3 - "${RC}" <<'PY'
import sys, re
rc = sys.argv[1]
theme = ("  <theme>\n"
         "    <name>Arc-Dark</name>\n"
         "    <iconTheme></iconTheme>\n"
         "    <fallbackIconTheme>hicolor</fallbackIconTheme>\n"
         "    <cornerRadius>4</cornerRadius>\n"
         "  </theme>")
data = open(rc).read()
if "<theme>" in data:
    data = re.sub(r"<theme>.*?</theme>", theme, data, flags=re.S)
else:
    data = data.replace("<desktops", theme + "\n  <desktops", 1)
open(rc, "w").write(data)
print("  labwc theme updated; keybindings untouched.")
PY
fi

echo "[5/5] Applying dark wallpaper + autostart..."
cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/autostart"
swaybg -c '#1e1e2e' >/dev/null 2>&1 &
waybar >/dev/null 2>&1 &
EOF
chmod +x "${ADMIN_HOME}/.config/labwc/autostart"
echo "  Dark background set for next login."

echo ""
echo "All theming applied."
echo " - SDDM: reboot to see changes"
echo " - Fuzzel: next launch"
echo " - Waybar: already running on top"
echo " - labwc: press W-S-r to reload"
