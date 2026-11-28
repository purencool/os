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

echo "[1/7] Updating system and installing core utilities, sudo, and acl..."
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
  procps

echo "[2/7] Installing Python runtime dependencies and build tools..."
apt-get install -y --no-install-recommends \
  python3 \
  python3-pip \
  python3-venv \
  pipx \
  build-essential \
  sqlite3

echo "[3/7] Detecting personal admin user..."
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

ADMIN_HOME="$(getent passwd "${ADMIN_USER}" | cut -d: -f6)"

if [[ "${INSTALL_WAYLAND_DESKTOP}" == "true" ]]; then
  echo "[4/7] Installing lightweight Wayland stack (labwc, greetd, waybar, foot, fuzzel, firefox-esr, pcmanfm)..."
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
    pcmanfm \
    firefox-esr \
    arc-theme \
    papirus-icon-theme \
    fonts-jetbrains-mono \
    fonts-dejavu-core

  # Ensure user can access input/video devices under seatd/Wayland
  for grp in seat video input render; do
    if getent group "${grp}" >/dev/null; then
      usermod -aG "${grp}" "${ADMIN_USER}"
    fi
  done
  systemctl enable --now seatd || true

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

  # Configure greetd + tuigreet to launch labwc directly without X11
  install -d -m 0755 /etc/greetd
  cat <<'EOF' > /etc/greetd/config.toml
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd labwc"
user = "_greetd"
EOF

  systemctl set-default graphical.target
  systemctl enable greetd

  # Create baseline labwc Wayland config for ADMIN_USER
  install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${ADMIN_HOME}/.config/labwc"

  cat <<'EOF' > "${ADMIN_HOME}/.config/labwc/environment"
MOZ_ENABLE_WAYLAND=1
GDK_BACKEND=wayland
QT_QPA_PLATFORM=wayland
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
    <keybind key="W-S-r"><action name="Reconfigure" /></keybind>
  </keyboard>
</labwc_config>
EOF

  chown -R "${ADMIN_USER}:${ADMIN_USER}" "${ADMIN_HOME}/.config/labwc"
fi

echo "[5/7] Installing Himalaya CLI email client, pass, workspace, and Python venv for '${ADMIN_USER}'..."
apt-get install -y --no-install-recommends pass

ARCH="$(uname -m)"
case "${ARCH}" in
  x86_64)  HIMALAYA_TARGET="x86_64-linux" ;;
  aarch64) HIMALAYA_TARGET="aarch64-linux" ;;
  *)
    echo "Error: Unsupported CPU architecture for Himalaya: ${ARCH}" >&2
    exit 1
    ;;
esac

TMP_DIR="$(mktemp -d)"
curl -fsSL "https://github.com/pimalaya/himalaya/releases/latest/download/himalaya.${HIMALAYA_TARGET}.tgz" \
  -o "${TMP_DIR}/himalaya.tgz"
tar -xzf "${TMP_DIR}/himalaya.tgz" -C /usr/local/bin himalaya
chmod 0755 /usr/local/bin/himalaya
rm -rf "${TMP_DIR}"

install -d -m 0750 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
  "${ADMIN_HOME}/workspace" \
  "${ADMIN_HOME}/.config/himalaya"

HIMALAYA_CFG="${ADMIN_HOME}/.config/himalaya/config.toml"
if [[ ! -f "${HIMALAYA_CFG}" ]]; then
  cat <<'EOF' > "${HIMALAYA_CFG}"
# Replace with your actual accounts and store passwords via:
#   pass insert email/primary
#   pass insert email/secondary

[accounts.primary]
default = true
email = "primary@example.com"
display-name = "Primary"

backend.type = "imap"
backend.host = "imap.example.com"
backend.port = 993
backend.encryption.type = "tls"
backend.login = "primary@example.com"
backend.auth.type = "password"
backend.auth.command = "pass show email/primary"

message.send.backend.type = "smtp"
message.send.backend.host = "smtp.example.com"
message.send.backend.port = 465
message.send.backend.encryption.type = "tls"
message.send.backend.login = "primary@example.com"
message.send.backend.auth.type = "password"
message.send.backend.auth.command = "pass show email/primary"

[accounts.secondary]
email = "secondary@example.com"
display-name = "Alerts"

backend.type = "imap"
backend.host = "imap.example.com"
backend.port = 993
backend.encryption.type = "tls"
backend.login = "secondary@example.com"
backend.auth.type = "password"
backend.auth.command = "pass show email/secondary"

message.send.backend.type = "smtp"
message.send.backend.host = "smtp.example.com"
message.send.backend.port = 465
message.send.backend.encryption.type = "tls"
message.send.backend.login = "secondary@example.com"
message.send.backend.auth.type = "password"
message.send.backend.auth.command = "pass show email/secondary"
EOF
  chown "${ADMIN_USER}:${ADMIN_USER}" "${HIMALAYA_CFG}"
  chmod 0600 "${HIMALAYA_CFG}"
fi

if [[ ! -d "${ADMIN_HOME}/venv" ]]; then
  su - "${ADMIN_USER}" -c "python3 -m venv ${ADMIN_HOME}/venv && ${ADMIN_HOME}/venv/bin/pip install --upgrade pip"
fi

echo "[6/7] Hardening system security and enabling automatic updates..."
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

echo "[7/7] Cleaning up package cache..."
apt-get autoremove -y
apt-get clean

echo "================================================================="
echo "Setup complete."
echo " - User '${ADMIN_USER}' configured with sudo + Wayland desktop."
echo " - Python venv ready at: ${ADMIN_HOME}/venv"
echo " - Wayland Desktop: labwc + greetd/tuigreet + waybar + foot + fuzzel"
echo " - Apps: firefox-esr (de-bloated) + pcmanfm"
echo " - Himalaya installed at: /usr/local/bin/himalaya ($(himalaya --version))"
echo " - Firewall active (all inbound ports blocked)."
echo "================================================================="
