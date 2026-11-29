#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: Run this script as root (e.g., su -)." >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

INSTALL_WAYLAND_DESKTOP="true"

echo "[1/6] Updating system and installing core utilities, sudo, and acl..."
apt-get update -y
apt-get upgrade -y
apt-get install -y --no-install-recommends \
  sudo \
  acl \
  ca-certificates \
  curl \
  wget \
  git \
  gnupg \
  jq \
  tmux \
  unzip \
  openssh-client \
  procps \
  acpi

echo "[2/6] Detecting personal admin user and configuring sudo..."
ADMIN_USER="${SUDO_USER:-}"
if [[ -z "${ADMIN_USER}" || "${ADMIN_USER}" == "root" ]]; then
  ADMIN_USER="$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1; exit}' /etc/passwd || true)"
fi

if [[ -z "${ADMIN_USER}" ]]; then
  echo "No personal user found."
  read -r -p "Enter a username to create as your personal admin account: " ADMIN_USER
  useradd -m -s /bin/bash -G sudo "${ADMIN_USER}"
  echo "Set a password for '${ADMIN_USER}' (used for login and sudo):"
  passwd "${ADMIN_USER}"
else
  usermod -aG sudo "${ADMIN_USER}"
fi

grep -Eq '^%sudo\s+' /etc/sudoers || echo '%sudo ALL=(ALL:ALL) ALL' >> /etc/sudoers

ADMIN_HOME="$(getent passwd "${ADMIN_USER}" | cut -d: -f6)"

if [[ "${INSTALL_WAYLAND_DESKTOP}" == "true" ]]; then
  echo "[3/6] Installing Wayland desktop stack + SDDM..."

  # Purge the greetd/seatd stack from any previous run of this script.
  # seatd conflicts with systemd-logind and breaks libseat session lookup.
  systemctl disable --now greetd seatd 2>/dev/null || true
  apt-get purge -y greetd tuigreet greetd-common seatd 2>/dev/null || true
  apt-get autoremove -y 2>/dev/null || true
  rm -f /etc/greetd/config.toml
  rm -f /etc/pam.d/greetd
  rm -f /etc/systemd/system/getty@tty1.service
  systemctl daemon-reload

  apt-get install -y --no-install-recommends \
    labwc \
    sddm \
    waybar \
    foot \
    fuzzel \
    swaybg \
    polkitd \
    libpam-systemd \
    dbus-user-session \
    libgl1-mesa-dri \
    pcmanfm \
    firefox-esr \
    arc-theme \
    fonts-jetbrains-mono \
    fonts-dejavu-core

  # GPU + input access for the compositor (logind handles the VT/seat)
  for grp in video input render; do
    if getent group "${grp}" >/dev/null; then
      usermod -aG "${grp}" "${ADMIN_USER}"
    fi
  done

  # Any leftover LightDM must not compete for tty1
  if systemctl list-unit-files 2>/dev/null | grep -q '^lightdm'; then
    systemctl disable --now lightdm 2>/dev/null || true
  fi

  # --- Register labwc as a selectable Wayland session ---------------------
  # SDDM builds its session list from *.desktop files in the Wayland
  # SessionDir (/usr/share/wayland-sessions).
  install -d -m 0755 /usr/share/wayland-sessions
  cat <<'EOF' > /usr/share/wayland-sessions/labwc.desktop
[Desktop Entry]
Name=labwc
Comment=Lightweight Wayland compositor
Exec=labwc
Type=Application
DesktopNames=labwc
EOF

  # --- SDDM configuration --------------------------------------------------
  # Plain X11 greeter is the most dependable host for launching Wayland
  # sessions on Debian. Avatars/icon imagery explicitly off.
  install -d -m 0755 /etc/sddm.conf.d
  cat <<'EOF' > /etc/sddm.conf.d/10-labwc-dark.conf
[General]
DisplayServer=x11-user
Numlock=on

[Theme]
# 'maldives' = flat dark background, no artwork, no icons.
# If unavailable on your Debian release, change to 'breeze'.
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

  systemctl enable sddm.service
  systemctl set-default graphical.target

  # --- Strip Firefox ESR telemetry / promos (unchanged) --------------------
  install -d -m 0755 /etc/firefox-esr/policies
  cat <<'EOF' > /etc/firefox-esr/policies/policies.json
{
  "policies": {
    "DisableTelemetry": true,
    "DisableFirefoxStudies": true,
    "DisablePocket": true,
    "DisableFirefoxAccounts": true,
    "DisableProfileImport": true,
    "DontCheckDefaultBrowser": true,
    "NoDefaultBookmarks": true,
    "OverrideFirstRunPage": "",
    "OverridePostUpdatePage": "",
    "FirefoxHome": {
      "Search": true,
      "TopSites": false,
      "SponsoredTopSites": false,
      "Highlights": false,
      "Pocket": false,
      "SponsoredPocket": false,
      "Snippets": false
    },
    "Preferences": {
      "layout.css.prefers-color-scheme.content-override": {
        "Value": 0,
        "Status": "default"
      },
      "browser.tabs.warnOnClose": {
        "Value": false,
        "Status": "default"
      }
    }
  }
}
EOF

  # --- Baseline labwc config ----------------------------------------------
  install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
    "${ADMIN_HOME}/.config/labwc" \
    "${ADMIN_HOME}/.config/waybox_placeholder" 2>/dev/null || true
  install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
    "${ADMIN_HOME}/.config/labwc" \
    "${ADMIN_HOME}/.config/waybar"

  cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/environment"
MOZ_ENABLE_WAYLAND=1
GDK_BACKEND=wayland
QT_QPA_PLATFORM=wayland
XCURSOR_SIZE=24
EOF

  cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/autostart"
swaybg -c '#1e1e2e' >/dev/null 2>&1 &
waybar >/dev/null 2>&1 &
gsettings set org.gnome.desktop.interface gtk-theme 'Arc-Dark' 2>/dev/null &
gsettings set org.gnome.desktop.interface icon-theme 'hicolor' 2>/dev/null &
EOF

  cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/rc.xml"
<?xml version="1.0"?>
<labwc_config>
  <core>
    <decoration>server</decoration>
  </core>
  <theme>
    <name>Arc-Dark</name>
    <iconTheme></iconTheme>
    <fallbackIconTheme>hicolor</fallbackIconTheme>
    <cornerRadius>4</cornerRadius>
  </theme>
  <desktops number="4" />
  <keyboard>
    <default />
    <keybind key="W-Return"><action name="Execute" command="foot" /></keybind>
    <keybind key="W-space"><action name="Execute" command="fuzzel" /></keybind>
    <keybind key="W-e"><action name="Execute" command="pcmanfm" /></keybind>
    <keybind key="W-b"><action name="Execute" command="firefox-esr" /></keybind>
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

  # --- Waybar baseline -----------------------------------------------------
  if [[ ! -f "${ADMIN_HOME}/.config/waybar/config.jsonc" ]]; then
    cat <<'EOF' > "${ADMIN_HOME}/.config/waybar/config.jsonc"
{
  "layer": "top",
  "position": "bottom",
  "height": 30,
  "modules-left": ["custom/apps", "custom/term", "custom/files", "custom/web", "wlr/taskbar"],
  "modules-right": ["battery", "clock"],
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
  fi

  chown -R "${ADMIN_USER}:${ADMIN_USER}" "${ADMIN_HOME}/.config"
fi

echo "[4/6] Creating workspace directory for '${ADMIN_USER}'..."
install -d -m 0750 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${ADMIN_HOME}/workspace"

echo "[5/6] Hardening system security and enabling automatic updates..."
apt-get install -y --no-install-recommends \
  ufw \
  fail2ban \
  unattended-upgrades \
  apt-listchanges

if grep -Eq '^#auth required pam_wheel\.so' /etc/pam.d/su; then
  sed -i 's|^#auth required pam_wheel\.so.*|auth required pam_wheel.so use_uid group=sudo|' /etc/pam.d/su
fi

ufw default deny incoming
ufw default allow outgoing
# Uncomment for remote SSH administration:
# ufw limit 22/tcp comment 'Rate-limited SSH'
ufw --force enable

if [[ -f /etc/ssh/sshd_config ]]; then
  cat > /etc/ssh/sshd_config.d/99-hardening.conf <<EOF
PermitRootLogin no
PasswordAuthentication no
PermitEmptyPasswords no
X11Forwarding no
MaxAuthTries 3
AllowUsers ${ADMIN_USER}
EOF
  systemctl restart ssh 2>/dev/null || true
fi

dpkg-reconfigure -f noninteractive unattended-upgrades
systemctl enable --now fail2ban

echo "[6/6] Cleaning up package cache..."
apt-get autoremove -y
apt-get clean

echo "================================================================="
echo "Setup complete."
echo " - User '${ADMIN_USER}' configured with sudo + Wayland desktop."
echo " - Login manager: SDDM (dark, no avatars) -> labwc session"
echo " - Session file: /usr/share/wayland-sessions/labwc.desktop"
echo " - Apps: foot, fuzzel, waybar, firefox-esr (de-bloated), pcmanfm"
echo " - Firewall active (all inbound ports blocked)."
echo ""
echo " Reboot now, then pick 'labwc' in the SDDM session menu."
echo "================================================================="
