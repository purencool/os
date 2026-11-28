#!/usr/bin/env bash
set -euo pipefail

# Resolve target user (supports running as your admin user or via sudo)
if [[ "${EUID}" -eq 0 && -n "${SUDO_USER:-}" ]]; then
  TARGET_USER="${SUDO_USER}"
  TARGET_HOME="$(getent passwd "${TARGET_USER}" | cut -d: -f6)"
  SUDO_CMD=""
elif [[ "${EUID}" -ne 0 ]]; then
  TARGET_USER="${USER}"
  TARGET_HOME="${HOME}"
  SUDO_CMD="sudo"
else
  echo "Error: Run this script as your personal admin user (e.g., ./theme.sh), not root." >&2
  exit 1
fi

echo "[1/7] Installing Wayland UI tools, dark GTK theme, icons, and fonts..."
${SUDO_CMD} apt-get update -y
${SUDO_CMD} apt-get install -y --no-install-recommends \
  labwc \
  waybar \
  foot \
  fuzzel \
  swaybg \
  pcmanfm \
  firefox-esr \
  arc-theme \
  papirus-icon-theme \
  fonts-jetbrains-mono \
  fonts-dejavu-core \
  acpi

echo "[2/7] Configuring GTK 2 & GTK 3 dark mode for '${TARGET_USER}'..."
mkdir -p "${TARGET_HOME}/.config/gtk-3.0"

cat <<'EOF' > "${TARGET_HOME}/.gtkrc-2.0"
gtk-theme-name="Arc-Dark"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="DejaVu Sans 10"
EOF

cat <<'EOF' > "${TARGET_HOME}/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
EOF

echo "[3/7] Styling Foot Wayland terminal with dark palette and JetBrains Mono..."
mkdir -p "${TARGET_HOME}/.config/foot"

cat <<'EOF' > "${TARGET_HOME}/.config/foot/foot.ini"
font=JetBrains Mono:size=11
pad=10x10

[scrollback]
lines=5000

[cursor]
style=block
blink=yes

[colors]
background=1e1e2e
foreground=cdd6f4
regular0=45475a
regular1=f38ba8
regular2=a6e3a1
regular3=f9e2af
regular4=89b4fa
regular5=f5c2e7
regular6=94e2d5
regular7=bac2de
bright0=585b70
bright1=f38ba8
bright2=a6e3a1
bright3=f9e2af
bright4=89b4fa
bright5=f5c2e7
bright6=94e2d5
bright7=a6adc8
selection-foreground=11111b
selection-background=89b4fa
EOF

echo "[4/7] Configuring centered Fuzzel Wayland application launcher..."
mkdir -p "${TARGET_HOME}/.config/fuzzel"

cat <<'EOF' > "${TARGET_HOME}/.config/fuzzel/fuzzel.ini"
[main]
font=JetBrains Mono:size=12
prompt="Apps > "
icon-theme=Papirus-Dark
icons-enabled=yes
lines=12
width=45
horizontal-pad=24
vertical-pad=16
inner-pad=10

[colors]
background=1e1e2ef2
text=cdd6f4ff
prompt=89b4faff
input=cdd6f4ff
match=89b4faff
selection=89b4faff
selection-text=11111bff
selection-match=11111bff
border=89b4faff

[border]
width=2
radius=0
EOF

echo "[5/7] Configuring Waybar bottom taskbar (Apps | Term | Files | Web, Taskbar, Battery %, Clock)..."
mkdir -p "${TARGET_HOME}/.config/waybar"

cat <<'EOF' > "${TARGET_HOME}/.config/waybar/config.jsonc"
{
  "layer": "top",
  "position": "bottom",
  "height": 30,
  "spacing": 4,
  "modules-left": [
    "custom/apps",
    "custom/term",
    "custom/files",
    "custom/web",
    "wlr/taskbar"
  ],
  "modules-right": [
    "battery",
    "clock"
  ],
  "custom/apps": {
    "format": " Apps ",
    "tooltip": false,
    "on-click": "fuzzel"
  },
  "custom/term": {
    "format": " Term ",
    "tooltip": false,
    "on-click": "foot"
  },
  "custom/files": {
    "format": " Files ",
    "tooltip": false,
    "on-click": "pcmanfm"
  },
  "custom/web": {
    "format": " Web ",
    "tooltip": false,
    "on-click": "firefox-esr"
  },
  "wlr/taskbar": {
    "format": "{icon} {title:.24}",
    "icon-size": 16,
    "icon-theme": "Papirus-Dark",
    "tooltip-format": "{title}",
    "on-click": "activate",
    "on-click-middle": "close"
  },
  "battery": {
    "interval": 30,
    "states": {
      "warning": 25,
      "critical": 12
    },
    "format": "BAT {capacity}%",
    "format-charging": "CHG {capacity}%",
    "format-plugged": "AC {capacity}%",
    "tooltip-format": "{timeTo} ({power}W)",
    "on-click": "foot -e sh -c 'acpi -V; read -n 1'"
  },
  "clock": {
    "format": "{:%a %d %b  %H:%M}",
    "tooltip-format": "<tt>{calendar}</tt>",
    "on-click": "foot -e sh -c 'cal -3; read -n 1'"
  }
}
EOF

cat <<'EOF' > "${TARGET_HOME}/.config/waybar/style.css"
* {
  border: none;
  border-radius: 0;
  font-family: "DejaVu Sans", "JetBrains Mono", sans-serif;
  font-size: 13px;
  min-height: 0;
}

window#waybar {
  background-color: #181825;
  color: #cdd6f4;
  border-top: 1px solid #313244;
}

#custom-apps,
#custom-term,
#custom-files,
#custom-web {
  background-color: #1e1e2e;
  color: #cdd6f4;
  padding: 0 8px;
  margin: 3px 2px;
  border: 1px solid #313244;
}

#custom-apps:hover,
#custom-term:hover,
#custom-files:hover,
#custom-web:hover {
  background-color: #89b4fa;
  color: #11111b;
}

#taskbar button {
  background-color: #1e1e2e;
  color: #bac2de;
  padding: 0 8px;
  margin: 3px 2px;
}

#taskbar button.active {
  background-color: #89b4fa;
  color: #11111b;
  font-weight: bold;
}

#battery,
#clock {
  background-color: #1e1e2e;
  color: #cdd6f4;
  padding: 0 10px;
  margin: 3px 3px;
  border: 1px solid #313244;
}

#battery.charging {
  color: #a6e3a1;
}

#battery.warning:not(.charging) {
  color: #f9e2af;
}

#battery.critical:not(.charging) {
  background-color: #f38ba8;
  color: #11111b;
  font-weight: bold;
}
EOF

echo "[6/7] Building dark labwc theme, autostart, and hotkeys (~/.config/labwc)..."
mkdir -p "${TARGET_HOME}/.config/labwc"

cat <<'EOF' > "${TARGET_HOME}/.config/labwc/environment"
MOZ_ENABLE_WAYLAND=1
GDK_BACKEND=wayland
QT_QPA_PLATFORM=wayland
XCURSOR_SIZE=24
EOF

cat <<'EOF' > "${TARGET_HOME}/.config/labwc/autostart"
swaybg -c '#1e1e2e' >/dev/null 2>&1 &
pkill -x waybar 2>/dev/null || true
waybar >/dev/null 2>&1 &
EOF

cat <<'EOF' > "${TARGET_HOME}/.config/labwc/themerc"
border.width: 2
padding.height: 24
window.active.border.color: #89b4fa
window.inactive.border.color: #313244
window.active.title.bg.color: #89b4fa
window.active.label.text.color: #11111b
window.inactive.title.bg.color: #181825
window.inactive.label.text.color: #cdd6f4
window.active.button.unpressed.image.color: #11111b
window.inactive.button.unpressed.image.color: #cdd6f4
menu.items.bg.color: #1e1e2e
menu.items.text.color: #cdd6f4
menu.items.active.bg.color: #89b4fa
menu.items.active.text.color: #11111b
menu.border.color: #45475a
osd.bg.color: #181825
osd.border.color: #89b4fa
osd.label.text.color: #cdd6f4
EOF

cat <<'EOF' > "${TARGET_HOME}/.config/labwc/rc.xml"
<?xml version="1.0"?>
<labwc_config>
  <core>
    <decoration>server</decoration>
  </core>

  <theme>
    <name>custom</name>
    <cornerRadius>0</cornerRadius>
    <font name="DejaVu Sans" size="10" />
  </theme>

  <desktops number="4" />

  <keyboard>
    <default />
    <keybind key="W-Return"><action name="Execute" command="foot" /></keybind>
    <keybind key="W-e"><action name="Execute" command="pcmanfm" /></keybind>
    <keybind key="W-b"><action name="Execute" command="firefox-esr" /></keybind>
    <keybind key="W-space"><action name="Execute" command="fuzzel" /></keybind>
    <keybind key="W-q"><action name="Close" /></keybind>
    <keybind key="W-m"><action name="ToggleMaximize" /></keybind>
    <keybind key="W-f"><action name="ToggleFullscreen" /></keybind>
    <keybind key="W-Left"><action name="SnapToEdge" direction="left" /></keybind>
    <keybind key="W-Right"><action name="SnapToEdge" direction="right" /></keybind>
    <keybind key="A-Tab"><action name="NextWindow" /></keybind>
    <keybind key="W-1"><action name="GoToDesktop" to="1" /></keybind>
    <keybind key="W-2"><action name="GoToDesktop" to="2" /></keybind>
    <keybind key="W-3"><action name="GoToDesktop" to="3" /></keybind>
    <keybind key="W-4"><action name="GoToDesktop" to="4" /></keybind>
    <keybind key="W-S-r"><action name="Reconfigure" /></keybind>
  </keyboard>
</labwc_config>
EOF

# Ensure ownership belongs to TARGET_USER if invoked via sudo
if [[ "${EUID}" -eq 0 ]]; then
  chown -R "${TARGET_USER}:${TARGET_USER}" \
    "${TARGET_HOME}/.gtkrc-2.0" \
    "${TARGET_HOME}/.config/gtk-3.0" \
    "${TARGET_HOME}/.config/foot" \
    "${TARGET_HOME}/.config/fuzzel" \
    "${TARGET_HOME}/.config/waybar" \
    "${TARGET_HOME}/.config/labwc"
fi

echo "[7/7] Reloading labwc and Waybar if a Wayland session is active..."
if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
  labwc --reconfigure || true
  pkill -x waybar 2>/dev/null || true
  nohup waybar >/dev/null 2>&1 &
fi

echo "================================================================="
echo "Wayland theme applied successfully for '${TARGET_USER}'!"
echo " - Compositor: labwc (#1e1e2e background via swaybg, #89b4fa active border)"
echo " - Taskbar: Waybar (Apps | Term | Files | Web, Taskbar, Battery %, Clock)"
echo " - Launcher: Fuzzel (Super + Space) | Terminal: Foot (Super + Enter)"
echo " - Browser: Firefox ESR (Super + B) | Files: PCManFM (Super + E)"
echo "================================================================="
