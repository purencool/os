#!/usr/bin/env bash
set -euo pipefail

# Ensure script is executed as root (required on minimal Debian before sudo exists)
if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: Run this script as root (e.g., su -)." >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
AGENT_USER="agent"
AGENT_HOME="/home/${AGENT_USER}"

# Set to "true" to install JWM (Joe's Window Manager) and start it at graphical login
INSTALL_JWM_DESKTOP="true"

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

echo "[2/7] Installing AI agent runtime dependencies (Python, build tools)..."
apt-get install -y --no-install-recommends \
  python3 \
  python3-pip \
  python3-venv \
  pipx \
  build-essential \
  sqlite3

if [[ "${INSTALL_JWM_DESKTOP}" == "true" ]]; then
  echo "[2b/7] Installing lightweight JWM desktop environment and Firefox ESR..."
  apt-get install -y --no-install-recommends \
    xorg \
    jwm \
    lightdm \
    lightdm-gtk-greeter \
    lxterminal \
    firefox-esr \
    fonts-dejavu-core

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

  # Ensure LightDM defaults to the JWM session upon login
  install -d -m 0755 /etc/lightdm/lightdm.conf.d
  cat <<'EOF' > /etc/lightdm/lightdm.conf.d/50-jwm.conf
[Seat:*]
user-session=jwm
EOF

  systemctl set-default graphical.target
  systemctl enable lightdm
fi

echo "[3/7] Installing Himalaya CLI email client and pass credential store..."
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

echo "[4/7] Creating unprivileged '${AGENT_USER}' user and Himalaya config..."
if ! id "${AGENT_USER}" &>/dev/null; then
  useradd -m -s /bin/bash -U "${AGENT_USER}"
  passwd -l "${AGENT_USER}" # Lock password login; access via root/SSH key or 'su - agent'
fi

# Explicitly ensure 'agent' is NOT in sudo, adm, wheel, or root groups
for grp in sudo adm wheel root; do
  if getent group "${grp}" >/dev/null && id -nG "${AGENT_USER}" | grep -qw "${grp}"; then
    gpasswd -d "${AGENT_USER}" "${grp}" || true
  fi
done

# Create isolated workspace and Himalaya config directory
install -d -m 0770 -o "${AGENT_USER}" -g "${AGENT_USER}" \
  "${AGENT_HOME}/workspace" \
  "${AGENT_HOME}/.config/himalaya"

# Write a starter multi-account Himalaya config if one does not already exist
HIMALAYA_CFG="${AGENT_HOME}/.config/himalaya/config.toml"
if [[ ! -f "${HIMALAYA_CFG}" ]]; then
  cat <<'EOF' > "${HIMALAYA_CFG}"
# Replace with your actual accounts and store passwords via:
#   pass insert email/primary
#   pass insert email/secondary

[accounts.primary]
default = true
email = "primary@example.com"
display-name = "AI Agent"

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
display-name = "AI Agent Alerts"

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
  chown "${AGENT_USER}:${AGENT_USER}" "${HIMALAYA_CFG}"
  chmod 0660 "${HIMALAYA_CFG}"
fi

# Set up an isolated Python virtual environment for the agent
su - "${AGENT_USER}" -c "python3 -m venv ${AGENT_HOME}/venv && ${AGENT_HOME}/venv/bin/pip install --upgrade pip"

echo "[5/7] Hardening system security and granting admin access to ${AGENT_HOME}..."
apt-get install -y --no-install-recommends \
  ufw \
  fail2ban \
  unattended-upgrades \
  apt-listchanges

# 1. Detect or create the personal admin user (non-root, non-agent)
ADMIN_USER="${SUDO_USER:-}"
if [[ -z "${ADMIN_USER}" || "${ADMIN_USER}" == "root" || "${ADMIN_USER}" == "${AGENT_USER}" ]]; then
  ADMIN_USER="$(awk -F: '$3 >= 1000 && $1 != "nobody" && $1 != "'"${AGENT_USER}"'" {print $1; exit}' /etc/passwd || true)"
fi

if [[ -z "${ADMIN_USER}" ]]; then
  echo "No personal admin user found."
  read -r -p "Enter a username to create as your personal admin account: " ADMIN_USER
  useradd -m -s /bin/bash -G sudo "${ADMIN_USER}"
  echo "Set a password for '${ADMIN_USER}' (used for desktop login and sudo):"
  passwd "${ADMIN_USER}"
else
  usermod -aG sudo "${ADMIN_USER}"
fi

# 2. Add admin user to the 'agent' group and set setgid + default ACLs on /home/agent
usermod -aG "${AGENT_USER}" "${ADMIN_USER}"
chmod 2770 "${AGENT_HOME}"
setfacl -R -m "g:${AGENT_USER}:rwX" "${AGENT_HOME}"
setfacl -R -d -m "g:${AGENT_USER}:rwX" "${AGENT_HOME}"

# Keep ~/.gnupg strictly 0700 owned by agent if it exists (required by GPG)
if [[ -d "${AGENT_HOME}/.gnupg" ]]; then
  chmod 0700 "${AGENT_HOME}/.gnupg"
  setfacl -b "${AGENT_HOME}/.gnupg" || true
fi

# 3. Restrict 'su' usage so 'agent' cannot attempt to switch to root
if grep -q "^# auth required pam_wheel.so" /etc/pam.d/su; then
  sed -i 's/^# auth required pam_wheel.so/auth required pam_wheel.so group=sudo/' /etc/pam.d/su
fi

# 4. Configure Firewall (Deny all incoming, allow outgoing)
ufw default deny incoming
ufw default allow outgoing
# Uncomment the line below if you administer this laptop remotely over SSH:
# ufw limit 22/tcp comment 'Rate-limited SSH'
ufw --force enable

# 5. Harden SSH if openssh-server is installed
if [[ -f /etc/ssh/sshd_config ]]; then
  cat <<'EOF' > /etc/ssh/sshd_config.d/99-agent-hardening.conf
PermitRootLogin no
PasswordAuthentication no
PermitEmptyPasswords no
X11Forwarding no
MaxAuthTries 3
AllowUsers agent
EOF
  systemctl restart ssh || true
fi

echo "[6/7] Enabling automatic security updates..."
dpkg-reconfigure -f noninteractive unattended-upgrades
systemctl enable --now fail2ban

echo "[7/7] Cleaning up package cache..."
apt-get autoremove -y
apt-get clean

echo "================================================================="
echo "Setup complete."
echo " - User '${AGENT_USER}' created with NO sudo/admin privileges."
echo " - Admin user '${ADMIN_USER}' granted sudo + direct r/w access to ${AGENT_HOME}."
echo " - Python venv ready at: ${AGENT_HOME}/venv"
echo " - JWM Desktop + Firefox ESR: ${INSTALL_JWM_DESKTOP} (starts via LightDM on reboot)"
echo " - Himalaya installed at: /usr/local/bin/himalaya ($(himalaya --version))"
echo " - Firewall active (all inbound ports blocked)."
echo "================================================================="
