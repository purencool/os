#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# [1/2] PNCOS Base OS Builder (Initial Full Build + Package Cache)
# ==============================================================================
WORK_DIR="$HOME/pncos-build"
OUTPUT_DIR="$HOME"
DISTRO_NAME="PNCOS"
TOOL_NAME="PNCOS"
TOOL_BINARY_NAME="pncos"

# Construct URLs safely so browser copy-paste never mangles domains
PROTO="http://"
MAIN_MIRROR="${PROTO}ftp.au.debian.org/debian"
SEC_MIRROR="${PROTO}security.debian.org/debian-security"

SOURCE_TOOL_PATH=""
if [[ -n "${1:-}" && -e "${1:-}" ]]; then
  SOURCE_TOOL_PATH="$(realpath "${1}")"
fi

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this script as a regular user with sudo privileges, not directly as root."
  exit 1
fi

echo "=== [1/6] Installing host build dependencies ==="
sudo apt-get update
sudo apt-get install -y \
  live-build debootstrap xorriso isolinux syslinux-common \
  parted dosfstools e2fsprogs zstd

for LB_SCRIPT in /usr/lib/live/build/lb_chroot_linux-image /usr/share/live/build/scripts/build/lb_chroot_linux-image; do
  if [[ -f "$LB_SCRIPT" ]]; then
    sudo sed -i 's|/dists/\${LB_PARENT_DISTRIBUTION}/Contents-|/dists/\${LB_PARENT_DISTRIBUTION}/main/Contents-|g' "$LB_SCRIPT"
    sudo sed -i 's|/dists/\${LB_DISTRIBUTION}/Contents-|/dists/\${LB_DISTRIBUTION}/main/Contents-|g' "$LB_SCRIPT"
  fi
done

echo "=== [2/6] Initializing clean live-build workspace at $WORK_DIR ==="
sudo rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

lb config \
  --distribution bookworm \
  --architecture amd64 \
  --binary-images iso-hybrid \
  --initsystem systemd \
  --apt-recommends false \
  --security false \
  --mirror-bootstrap "$MAIN_MIRROR" \
  --parent-mirror-bootstrap "$MAIN_MIRROR" \
  --mirror-chroot "$MAIN_MIRROR" \
  --parent-mirror-chroot "$MAIN_MIRROR" \
  --mirror-binary "$MAIN_MIRROR" \
  --parent-mirror-binary "$MAIN_MIRROR" \
  --archive-areas "main contrib non-free-firmware" \
  --bootappend-live "boot=live components quiet splash" \
  --iso-application "$DISTRO_NAME" \
  --iso-volume "$DISTRO_NAME"

# Ensure config/bootstrap uses the exact mirror
sed -i "s|http://debian.org|$MAIN_MIRROR|g" config/bootstrap
sed -i "s|http://debian.org|$MAIN_MIRROR|g" config/bootstrap

mkdir -p config/archives
printf "deb %s bookworm-security main contrib non-free-firmware\n" "$SEC_MIRROR" > config/archives/security.list.chroot
printf "deb %s bookworm-security main contrib non-free-firmware\n" "$SEC_MIRROR" > config/archives/security.list.binary

echo "=== [3/6] Defining base system packages ==="
mkdir -p config/package-lists
cat << 'EOF' > config/package-lists/minimal-system.list.chroot
systemd-sysv
libpam-systemd
live-boot
live-config
live-config-systemd
zstd
isolinux
syslinux-common
xorg
jwm
lightdm
lxterminal
lxpolkit
dbus-x11
gnome-themes-extra
mesa-vulkan-drivers
libvulkan1
xdg-desktop-portal
xdg-desktop-portal-gtk
gnome-keyring
libsecret-1-0
fonts-liberation
fonts-noto-color-emoji
network-manager
wpasupplicant
wireless-tools
rfkill
firmware-linux-free
firmware-iwlwifi
firmware-realtek
firmware-atheros
firmware-brcm80211
firefox-esr
git
vim
synaptic
apt-xapian-index
python3-six
calamares
calamares-settings-debian
sudo
nano
curl
ca-certificates
EOF

echo "=== [4/6] Bundling custom software tool ==="
mkdir -p config/includes.chroot/usr/local/bin

if [[ -n "$SOURCE_TOOL_PATH" && -f "$SOURCE_TOOL_PATH" ]]; then
  echo "Copying custom tool from: $SOURCE_TOOL_PATH"
  cp "$SOURCE_TOOL_PATH" "config/includes.chroot/usr/local/bin/$TOOL_BINARY_NAME"
else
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

echo "=== [5/6] Adding base chroot setup hook ==="
mkdir -p config/hooks/normal
cat << 'EOF' > config/hooks/normal/0100-base-system.hook.chroot
#!/bin/sh
set -e
systemctl enable NetworkManager
EOF
chmod +x config/hooks/normal/0100-base-system.hook.chroot

echo "=== [6/6] Building base bootable ISO (this takes 5-15 minutes) ==="
sudo lb build

ISO_FILE=$(ls -1 *.iso | head -n 1)
sudo chown -R "$USER:$USER" "$WORK_DIR"
cp "$WORK_DIR/$ISO_FILE" "$OUTPUT_DIR/pncos-base.iso"

echo "=================================================================="
echo "BASE BUILD COMPLETE!"
echo "Base ISO: $OUTPUT_DIR/pncos-base.iso"
echo "Next step: Run ~/os/config.sh to apply theme, user/password & resave."
echo "=================================================================="#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# [1/2] PNCOS Base OS Builder (Initial Full Build + Package Cache)
# ==============================================================================
WORK_DIR="$HOME/pncos-build"
OUTPUT_DIR="$HOME"
DISTRO_NAME="PNCOS"
TOOL_NAME="PNCOS"
TOOL_BINARY_NAME="pncos"

# Construct URLs safely so browser copy-paste never mangles domains
PROTO="http://"
MAIN_MIRROR="${PROTO}ftp.au.debian.org/debian"
SEC_MIRROR="${PROTO}security.debian.org/debian-security"

SOURCE_TOOL_PATH=""
if [[ -n "${1:-}" && -e "${1:-}" ]]; then
  SOURCE_TOOL_PATH="$(realpath "${1}")"
fi

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this script as a regular user with sudo privileges, not directly as root."
  exit 1
fi

echo "=== [1/6] Installing host build dependencies ==="
sudo apt-get update
sudo apt-get install -y \
  live-build debootstrap xorriso isolinux syslinux-common \
  parted dosfstools e2fsprogs zstd

for LB_SCRIPT in /usr/lib/live/build/lb_chroot_linux-image /usr/share/live/build/scripts/build/lb_chroot_linux-image; do
  if [[ -f "$LB_SCRIPT" ]]; then
    sudo sed -i 's|/dists/\${LB_PARENT_DISTRIBUTION}/Contents-|/dists/\${LB_PARENT_DISTRIBUTION}/main/Contents-|g' "$LB_SCRIPT"
    sudo sed -i 's|/dists/\${LB_DISTRIBUTION}/Contents-|/dists/\${LB_DISTRIBUTION}/main/Contents-|g' "$LB_SCRIPT"
  fi
done

echo "=== [2/6] Initializing clean live-build workspace at $WORK_DIR ==="
sudo rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

lb config \
  --distribution bookworm \
  --architecture amd64 \
  --binary-images iso-hybrid \
  --initsystem systemd \
  --apt-recommends false \
  --security false \
  --mirror-bootstrap "$MAIN_MIRROR" \
  --parent-mirror-bootstrap "$MAIN_MIRROR" \
  --mirror-chroot "$MAIN_MIRROR" \
  --parent-mirror-chroot "$MAIN_MIRROR" \
  --mirror-binary "$MAIN_MIRROR" \
  --parent-mirror-binary "$MAIN_MIRROR" \
  --archive-areas "main contrib non-free-firmware" \
  --bootappend-live "boot=live components quiet splash" \
  --iso-application "$DISTRO_NAME" \
  --iso-volume "$DISTRO_NAME"

# Ensure config/bootstrap uses the exact mirror
sed -i "s|http://debian.org|$MAIN_MIRROR|g" config/bootstrap
sed -i "s|http://debian.org|$MAIN_MIRROR|g" config/bootstrap

mkdir -p config/archives
printf "deb %s bookworm-security main contrib non-free-firmware\n" "$SEC_MIRROR" > config/archives/security.list.chroot
printf "deb %s bookworm-security main contrib non-free-firmware\n" "$SEC_MIRROR" > config/archives/security.list.binary

echo "=== [3/6] Defining base system packages ==="
mkdir -p config/package-lists
cat << 'EOF' > config/package-lists/minimal-system.list.chroot
systemd-sysv
libpam-systemd
live-boot
live-config
live-config-systemd
zstd
isolinux
syslinux-common
xorg
jwm
lightdm
lxterminal
lxpolkit
dbus-x11
gnome-themes-extra
mesa-vulkan-drivers
libvulkan1
xdg-desktop-portal
xdg-desktop-portal-gtk
gnome-keyring
libsecret-1-0
fonts-liberation
fonts-noto-color-emoji
network-manager
wpasupplicant
wireless-tools
rfkill
firmware-linux-free
firmware-iwlwifi
firmware-realtek
firmware-atheros
firmware-brcm80211
firefox-esr
git
vim
synaptic
apt-xapian-index
python3-six
calamares
calamares-settings-debian
sudo
nano
curl
ca-certificates
EOF

echo "=== [4/6] Bundling custom software tool ==="
mkdir -p config/includes.chroot/usr/local/bin

if [[ -n "$SOURCE_TOOL_PATH" && -f "$SOURCE_TOOL_PATH" ]]; then
  echo "Copying custom tool from: $SOURCE_TOOL_PATH"
  cp "$SOURCE_TOOL_PATH" "config/includes.chroot/usr/local/bin/$TOOL_BINARY_NAME"
else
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

echo "=== [5/6] Adding base chroot setup hook ==="
mkdir -p config/hooks/normal
cat << 'EOF' > config/hooks/normal/0100-base-system.hook.chroot
#!/bin/sh
set -e
systemctl enable NetworkManager
EOF
chmod +x config/hooks/normal/0100-base-system.hook.chroot

echo "=== [6/6] Building base bootable ISO (this takes 5-15 minutes) ==="
sudo lb build

ISO_FILE=$(ls -1 *.iso | head -n 1)
sudo chown -R "$USER:$USER" "$WORK_DIR"
cp "$WORK_DIR/$ISO_FILE" "$OUTPUT_DIR/pncos-base.iso"

echo "=================================================================="
echo "BASE BUILD COMPLETE!"
echo "Base ISO: $OUTPUT_DIR/pncos-base.iso"
echo "Next step: Run ~/os/config.sh to apply theme, user/password & resave."
echo "=================================================================="
