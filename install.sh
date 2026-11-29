#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: Run this script as root (e.g., su -)." >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

INSTALL_WAYLAND_DESKTOP="true"

echo "[1/7] Updating system and installing core utilities..."
apt-get update -y
apt-get upgrade -y
apt-get install -y --no-install-recommends \
  sudo acl ca-certificates curl wget git gnupg jq tmux \
  unzip openssh-client procps acpi vim

echo "[2/7] Detecting personal admin user and configuring sudo..."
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
  echo "[3/7] Installing Wayland desktop stack + SDDM..."

  apt-get install -y --no-install-recommends \
    labwc sddm waybar kitty fuzzel swaybg polkitd \
    libpam-systemd dbus-user-session libgl1-mesa-dri \
    pcmanfm firefox-esr arc-theme \
    fonts-jetbrains-mono fonts-dejavu-core \
    wlr-randr

  # GPU + input access
  for grp in video input render; do
    if getent group "${grp}" >/dev/null; then
      usermod -aG "${grp}" "${ADMIN_USER}"
    fi
  done

  # Remove any leftover X11 DMs
  for dm in lightdm gdm3 lxdm; do
    if systemctl list-unit-files 2>/dev/null | grep -q "^${dm}"; then
      systemctl disable --now "${dm}" 2>/dev/null || true
    fi
  done

  # Register labwc as a Wayland session so SDDM lists it
  install -d -m 0755 /usr/share/wayland-sessions
  cat <<'EOF' > /usr/share/wayland-sessions/labwc.desktop
[Desktop Entry]
Name=labwc
Comment=Lightweight Wayland compositor
Exec=labwc
Type=Application
DesktopNames=labwc
EOF

  # Tell SDDM where to find Wayland sessions (functional, not cosmetic)
  install -d -m 0755 /etc/sddm.conf.d
  cat <<'EOF' > /etc/sddm.conf.d/10-wayland.conf
[General]
DisplayServer=x11-user

[Wayland]
SessionDir=/usr/share/wayland-sessions
SessionCommand=/usr/share/sddm/scripts/wayland-session
SessionLogFile=.local/share/sddm/wayland-session.log
EOF

  systemctl enable sddm.service
  systemctl set-default graphical.target

  # Firefox ESR policies (system-wide privacy, not theming)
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
        "Value": 0, "Status": "default"
      },
      "browser.tabs.warnOnClose": {
        "Value": false, "Status": "default"
      }
    }
  }
}
EOF

  # Wayland backend hints so GTK/Qt/Firefox use Wayland instead of XWayland
  install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
    "${ADMIN_HOME}/.config/labwc"

  cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/environment"
MOZ_ENABLE_WAYLAND=1
GDK_BACKEND=wayland
QT_QPA_PLATFORM=wayland
XCURSOR_SIZE=24
EOF

  chown "${ADMIN_USER}:${ADMIN_USER}" "${ADMIN_HOME}/.config/labwc/environment"
fi

echo "[4/7] Creating workspace directory..."
install -d -m 0750 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${ADMIN_HOME}/workspace"

echo "[5/7] Hardening security and enabling automatic updates..."
apt-get install -y --no-install-recommends \
  ufw fail2ban unattended-upgrades apt-listchanges

if grep -Eq '^#auth required pam_wheel\.so' /etc/pam.d/su; then
  sed -i 's|^#auth required pam_wheel\.so.*|auth required pam_wheel.so use_uid group=sudo|' /etc/pam.d/su
fi

ufw default deny incoming
ufw default allow outgoing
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

cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/autostart"
swaybg -c '#1e1e2e' >/dev/null 2>&1 &
waybar >/dev/null 2>&1 &
# Example multi-monitor layout — edit connectors to match your hardware
wlr-randr --output eDP-1 --mode 1920x1080 --primary 2>/dev/null &
wlr-randr --output HDMI-1 --mode 1920x1080 --right-of eDP-1 2>/dev/null &
EOF

echo "[6/7] Cleaning up package cache..."
apt-get autoremove -y
apt-get clean

echo "[7/7] Base install complete."
echo " - User '${ADMIN_USER}' has sudo and access to GPU/input devices."
echo " - SDDM enabled with labwc registered as a Wayland session."
echo " - Firewall active (all inbound ports blocked)."
echo ""
echo " Now run as '${ADMIN_USER}':"
echo "   ./keybindings.sh   # window keybindings"
echo "   ./theme.sh         # dark theme, panel, launcher colors"
echo ""
echo " Then reboot and pick 'labwc' in the SDDM session menu."
