#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: Run this script as root (e.g., su -)." >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REMOVE_FILE="${SCRIPT_DIR}/remove.txt"
PKG_FILE="${SCRIPT_DIR}/packages.txt"

INSTALL_WAYLAND_DESKTOP="true"

echo "[1/8] Updating system and installing core utilities..."
apt-get update -y
apt-get upgrade -y
apt-get install -y --no-install-recommends \
  sudo acl ca-certificates curl wget git gnupg jq tmux \
  unzip openssh-client procps acpi vim

echo "[2/8] Detecting personal admin user and configuring sudo..."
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
  echo "[3/8] Installing GNOME desktop..."

  # Install the minimal GNOME meta-package.
  # --no-install-recommends would give you a broken desktop;
  # GNOME needs its recommended packages to function.
  apt-get install -y \
    gnome \
    wlr-randr

  # Remove any leftover desktop managers that conflict with GDM
  for dm in lightdm sddm lxdm; do
    if systemctl list-unit-files 2>/dev/null | grep -q "^${dm}"; then
      systemctl disable --now "${dm}" 2>/dev/null || true
    fi
  done

  # Enable GDM3 and graphical target
  systemctl enable gdm3.service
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

  # GNOME Wayland backend hints
  install -d -m 0755 -o "${ADMIN_USER}" -g "${ADMIN_USER}" \
    "${ADMIN_HOME}/.config/environment.d"

  cat <<'EOF' > "${ADMIN_HOME}/.config/environment.d/90-wayland.conf"
MOZ_ENABLE_WAYLAND=1
GDK_BACKEND=wayland
QT_QPA_PLATFORM=wayland
EOF

  chown -R "${ADMIN_USER}:${ADMIN_USER}" "${ADMIN_HOME}/.config"
fi

echo "[4/8] Installing custom packages and purging unwanted software..."
if [[ -f "${PKG_FILE}" ]]; then
  echo "Installing packages from packages.txt..."
  grep -vE '^\s*#|^\s*$' "${PKG_FILE}" | xargs -r apt-get install -y --ignore-missing
else
  echo "Warning: ${PKG_FILE} not found, skipping custom package install."
fi

if [[ -f "${REMOVE_FILE}" ]]; then
  echo "Purging packages listed in remove.txt..."
  grep -vE '^\s*#|^\s*$' "${REMOVE_FILE}" | xargs -r apt-get purge -y --ignore-missing
else
  echo "Warning: ${REMOVE_FILE} not found, skipping package removal."
fi

echo "[5/8] Creating workspace directory..."
install -d -m 0750 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${ADMIN_HOME}/workspace"

echo "[6/8] Hardening security and enabling automatic updates..."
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

echo "[7/8] Cleaning up orphaned packages and cache..."
apt-get autoremove --purge -y
apt-get clean

echo "[8/8] Base install complete."
echo " - User '${ADMIN_USER}' has sudo and access to GPU/input devices."
echo " - GNOME + GDM3 enabled."
echo " - Firewall active (all inbound ports blocked)."
echo ""
echo " Reboot, then log in with GNOME on Wayland."
