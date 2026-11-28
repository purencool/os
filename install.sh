
#!/usr/bin/env bash
set -euo pipefail

# Ensure script is executed as root (required on minimal Debian before sudo exists)
if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: Run this script as root (e.g., su -)." >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

# Set to "true" to install the lightweight Wayland desktop (labwc + greetd)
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

# Ensure the %sudo group rule is enabled in /etc/sudoers
grep -Eq '^%sudo\s+' /etc/sudoers || echo '%sudo ALL=(ALL:ALL) ALL' >> /etc/sudoers

ADMIN_HOME="$(getent passwd "${ADMIN_USER}" | cut -d: -f6)"

if [[ "${INSTALL_WAYLAND_DESKTOP}" == "true" ]]; then
  echo "[3/6] Installing Wayland desktop stack and session/login dependencies..."
  apt-get install -y --no-install-recommends \
    labwc \
    greetd \
    tuigreet \
    waybar \
    foot \
    fuzzel \
    swaybg \
    seatd \
    polkitd \
    libpam-systemd \
    dbus-user-session \
    libgl1-mesa-dri \
    pcmanfm \
    firefox-esr \
    arc-theme \
    papirus-icon-theme \
    fonts-jetbrains-mono \
    fonts-dejavu-core

  # Grant user access to seat, input, and GPU/DRM devices for Wayland
  for grp in seat video input render; do
    if getent group "${grp}" >/dev/null; then
      usermod -aG "${grp}" "${ADMIN_USER}"
    fi
  done
  systemctl enable --now seatd || true

  # Disable LightDM if migrating from X11 so it does not conflict with greetd on tty1
  if systemctl is-enabled lightdm >/dev/null 2>&1; then
    systemctl disable lightdm || true
  fi

  # Strip telemetry, Pocket, sponsored tiles, and first-run promos from Firefox ESR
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

  # Detect the greetd system user (_greetd on Debian) and configure tuigreet -> labwc
  GREETD_USER="_greetd"
  if ! id "${GREETD_USER}" >/dev/null 2>&1; then
    GREETD_USER="greetd"
  fi

  install -d -m 0755 /etc/greetd
  cat <<EOF > /etc/greetd/config.toml
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd labwc"
user = "${GREETD_USER}"
EOF

  systemctl set-default graphical.target
  systemctl enable greetd

  # Create baseline labwc Wayland config for ADMIN_USER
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
EOF

  cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/rc.xml"
<?xml version="1.0"?>
<labwc_config>
  <core>
    <decoration>server</decoration>
  </core>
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

  # Baseline Waybar config so the bar renders immediately on first login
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
    "format": "{icon} {title:.24}",
    "icon-size": 16,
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

  chown -R "${ADMIN_USER}:${ADMIN_USER}" \
    "${ADMIN_HOME}/.config/labwc" \
    "${ADMIN_HOME}/.config/waybar"
fi

echo "[4/6] Creating workspace directory for '${ADMIN_USER}'..."
install -d -m 0750 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${ADMIN_HOME}/workspace"

echo "[5/6] Hardening system security and enabling automatic updates..."
apt-get install -y --no-install-recommends \
  ufw \
  fail2ban \
  unattended-upgrades \
  apt-listchanges

# Restrict 'su' usage to members of the sudo group
if grep -q "^# auth required pam_wheel.so" /etc/pam.d/su; then
  sed -i 's/^# auth required pam_wheel.so/auth required pam_wheel.so group=sudo/' /etc/pam.d/su
fi

# Configure Firewall (Deny all incoming, allow outgoing)
ufw default deny incoming
ufw default allow outgoing
# Uncomment the line below if you administer this laptop remotely over SSH:
# ufw limit 22/tcp comment 'Rate-limited SSH'
ufw --force enable

# Harden SSH if openssh-server is installed
if [[ -f /etc/ssh/sshd_config ]]; then
  cat <<EOF > /etc/ssh/sshd_config.d/99-hardening.conf
PermitRootLogin no
PasswordAuthentication no
PermitEmptyPasswords no
X11Forwarding no
MaxAuthTries 3
AllowUsers ${ADMIN_USER}
EOF
  systemctl restart ssh || true
fi

dpkg-reconfigure -f noninteractive unattended-upgrades
systemctl enable --now fail2ban

echo "[6/6] Cleaning up package cache..."
apt-get autoremove -y
apt-get clean

echo "================================================================="
echo "Setup complete."
echo " - User '${ADMIN_USER}' configured with sudo + Wayland desktop."
echo " - Login stack: greetd + tuigreet + seatd + libpam-systemd -> labwc"
echo " - Apps: foot, fuzzel, waybar, firefox-esr (de-bloated), pcmanfm"
echo " - Firewall active (all inbound ports blocked)."
echo "================================================================="
