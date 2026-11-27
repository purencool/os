#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# CONFIGURATION VARIABLES (Edit these before running)
# ==============================================================================
WORK_DIR="$HOME/os"
DISTRO_NAME="PNCOS"
TOOL_NAME="PNCOS"
TOOL_BINARY_NAME="pncos"
# Optional: Pass the path to your compiled binary or script as the 1st argument.
# If left empty or not found, a sample launcher script will be generated.
SOURCE_TOOL_PATH="${1:-}"
# ==============================================================================

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this script as a regular user with sudo privileges, not directly as root."
  exit 1
fi

echo "=== [1/7] Installing host build dependencies ==="
sudo apt-get update
sudo apt-get install -y live-build debootstrap xorriso isolinux syslinux-common parted dosfstools e2fsprogs

# Patch Ubuntu's live-build script to look in dists/bookworm/main/Contents-amd64.gz
for LB_SCRIPT in /usr/lib/live/build/lb_chroot_linux-image /usr/share/live/build/scripts/build/lb_chroot_linux-image; do
  if [[ -f "$LB_SCRIPT" ]]; then
    sudo sed -i 's|/dists/\${LB_PARENT_DISTRIBUTION}/Contents-|/dists/\${LB_PARENT_DISTRIBUTION}/main/Contents-|g' "$LB_SCRIPT"
    sudo sed -i 's|/dists/\${LB_DISTRIBUTION}/Contents-|/dists/\${LB_DISTRIBUTION}/main/Contents-|g' "$LB_SCRIPT"
  fi
done

echo "=== [2/7] Initializing clean live-build workspace at $WORK_DIR ==="
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

# Use deb.debian.org mirrors, systemd init, and --security false to configure bookworm-security cleanly
lb config \
  --distribution bookworm \
  --architecture amd64 \
  --binary-images iso-hybrid \
  --initsystem systemd \
  --apt-recommends false \
  --security false \
  --mirror-bootstrap "http://deb.debian.org/debian/" \
  --mirror-chroot "http://deb.debian.org/debian/" \
  --mirror-binary "http://deb.debian.org/debian/" \
  --archive-areas "main contrib non-free-firmware" \
  --bootappend-live "boot=live components persistence quiet splash" \
  --iso-application "$DISTRO_NAME" \
  --iso-volume "$DISTRO_NAME"

# Explicitly configure Debian 12's 'bookworm-security' repository
mkdir -p config/archives
echo "deb http://security.debian.org/debian-security bookworm-security main contrib non-free-firmware" > config/archives/security.list.chroot
echo "deb http://security.debian.org/debian-security bookworm-security main contrib non-free-firmware" > config/archives/security.list.binary

echo "=== [3/7] Defining minimal UI, Wi-Fi firmware, browser, git, and installer ==="
mkdir -p config/package-lists
cat << 'EOF' > config/package-lists/minimal-system.list.chroot
# Init & Live Boot Support
systemd-sysv
live-boot
live-config
live-config-systemd

# Bootloader support inside chroot
isolinux
syslinux-common

# Core Display & Minimal Window Manager
xorg
jwm
lightdm
lxterminal
lxpolkit
dbus-x11

# Networking & Wireless Firmware
network-manager
network-manager-gnome
wpasupplicant
wireless-tools
rfkill
firmware-linux-free
firmware-iwlwifi
firmware-realtek
firmware-atheros
firmware-brcm80211

# Browser & Developer Tools
firefox-esr
git

# GUI Package Manager (python3-six required when --apt-recommends false is used)
synaptic
apt-xapian-index
python3-six

# Hardware OS Installer
calamares
calamares-settings-debian

# Essential Live & Disk Utilities
sudo
nano
curl
ca-certificates
EOF

echo "=== [4/7] Bundling your custom software tool ==="
mkdir -p config/includes.chroot/usr/local/bin

if [[ -n "$SOURCE_TOOL_PATH" && -f "$SOURCE_TOOL_PATH" ]]; then
  echo "Copying custom tool from: $SOURCE_TOOL_PATH"
  cp "$SOURCE_TOOL_PATH" "config/includes.chroot/usr/local/bin/$TOOL_BINARY_NAME"
else
  echo "No external tool provided. Creating a sample executable at /usr/local/bin/$TOOL_BINARY_NAME"
  cat << EOF > "config/includes.chroot/usr/local/bin/$TOOL_BINARY_NAME"
#!/usr/bin/env bash
lxterminal -t "$TOOL_NAME" -e bash -c '
  echo "=========================================="
  echo "  Welcome to $DISTRO_NAME!                "
  echo "=========================================="
  echo "Replace /usr/local/bin/$TOOL_BINARY_NAME with your own app."
  echo ""
  exec bash
'
EOF
fi
chmod +x "config/includes.chroot/usr/local/bin/$TOOL_BINARY_NAME"

echo "=== [5/7] Configuring LightDM autologin and JWM menu + auto-launch ==="
# 1. LightDM Autologin for the default live user ('user')
mkdir -p config/includes.chroot/etc/lightdm/lightdm.conf.d
cat << 'EOF' > config/includes.chroot/etc/lightdm/lightdm.conf.d/autologin.conf
[Seat:*]
autologin-user=user
autologin-user-timeout=0
user-session=jwm
EOF

# 2. JWM Configuration: Menu, Taskbar, Polkit agent, Network applet, and Auto-Launch Tool
mkdir -p config/includes.chroot/etc/jwm
cat << EOF > config/includes.chroot/etc/jwm/system.jwmrc
<?xml version="1.0"?>
<JWM>
  <!-- Programs that auto-launch immediately on boot -->
  <StartupCommand>lxpolkit &amp;</StartupCommand>
  <StartupCommand>nm-applet &amp;</StartupCommand>
  <StartupCommand>/usr/local/bin/$TOOL_BINARY_NAME &amp;</StartupCommand>

  <!-- Simple Start Menu -->
  <RootMenu onroot="123">
    <Program label="$TOOL_NAME">/usr/local/bin/$TOOL_BINARY_NAME</Program>
    <Program label="Firefox">firefox-esr</Program>
    <Program label="Terminal">lxterminal</Program>
    <Program label="Package Manager (Synaptic)">pkexec synaptic</Program>
    <Separator/>
    <Program label="Install OS to Hard Drive">pkexec calamares</Program>
    <Separator/>
    <Restart label="Reload Menu"/>
    <Program label="Reboot">systemctl reboot</Program>
    <Program label="Shut Down">systemctl poweroff</Program>
  </RootMenu>

  <!-- Bottom Panel -->
  <Tray x="0" y="-1" height="30" autohide="off">
    <TrayButton label="Menu">root:1</TrayButton>
    <TaskList maxwidth="256"/>
    <Dock/>
    <Clock format="%H:%M"/>
  </Tray>

  <Desktops width="1" height="1"/>

  <WindowStyle>
    <Font>Sans-10:bold</Font>
    <Width>4</Width>
    <Height>22</Height>
    <Active>
      <Foreground>#FFFFFF</Foreground>
      <Background>#2B5B84</Background>
    </Active>
    <Inactive>
      <Foreground>#CCCCCC</Foreground>
      <Background>#333333</Background>
    </Inactive>
  </WindowStyle>
</JWM>
EOF

echo "=== [6/7] Adding chroot setup hook for NetworkManager ==="
mkdir -p config/hooks/normal
cat << 'EOF' > config/hooks/normal/0100-setup-system.hook.chroot
#!/bin/sh
set -e

# Enable NetworkManager at boot
systemctl enable NetworkManager
EOF
chmod +x config/hooks/normal/0100-setup-system.hook.chroot

echo "=== [7/7] Building the bootable ISO (this takes 5-15 minutes) ==="
sudo lb build

ISO_FILE=$(ls -1 *.iso | head -n 1)
echo "=================================================================="
echo "BUILD COMPLETE!"
echo "ISO Location: $WORK_DIR/$ISO_FILE"
echo "=================================================================="