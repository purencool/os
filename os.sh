#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# PNCOS Custom Debian Live & Installable ISO Builder
# ==============================================================================
WORK_DIR="$HOME/pncos-build"
OUTPUT_DIR="$HOME"
DISTRO_NAME="PNCOS"
TOOL_NAME="PNCOS"
TOOL_BINARY_NAME="pncos"

# Construct URLs safely so copy-paste never mangles domains
PROTO="http://"
MAIN_MIRROR="${PROTO}ftp.au.debian.org/debian"
SEC_MIRROR="${PROTO}security.debian.org/debian-security"

# Default Live Credentials (can be overridden when prompted or via env vars)
LIVE_USER="${LIVE_USER:-pnc}"
LIVE_PASS="${LIVE_PASS:-}"

SOURCE_TOOL_PATH=""
if [[ -n "${1:-}" && -e "${1:-}" ]]; then
  SOURCE_TOOL_PATH="$(realpath "${1}")"
fi

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this script as a regular user with sudo privileges, not directly as root."
  exit 1
fi

# Prompt for Live USB Username and Password before starting the build
read -r -p "Enter Live USB username [default: $LIVE_USER]: " input_user
LIVE_USER="${input_user:-$LIVE_USER}"

while [[ -z "$LIVE_PASS" ]]; do
  read -r -s -p "Enter Live USB password for '$LIVE_USER': " LIVE_PASS
  echo ""
  if [[ -z "$LIVE_PASS" ]]; then
    echo "Password cannot be empty."
  fi
done

echo "=== [1/7] Installing host build dependencies ==="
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

echo "=== [2/7] Initializing clean live-build workspace at $WORK_DIR ==="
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
  --bootappend-live "boot=live components username=$LIVE_USER quiet splash" \
  --iso-application "$DISTRO_NAME" \
  --iso-volume "$DISTRO_NAME"

# Force mirror replacement inside config/bootstrap in case lb config kept defaults
sed -i "s|http://debian.org|$MAIN_MIRROR|g" config/bootstrap
sed -i "s|http://debian.org|$MAIN_MIRROR|g" config/bootstrap

mkdir -p config/archives
printf "deb %s bookworm-security main contrib non-free-firmware\n" "$SEC_MIRROR" > config/archives/security.list.chroot
printf "deb %s bookworm-security main contrib non-free-firmware\n" "$SEC_MIRROR" > config/archives/security.list.binary

echo "=== [3/7] Defining system packages ==="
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

echo "=== [4/7] Bundling custom software tool ==="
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

echo "=== [5/7] Configuring User, XDG Portals, Dark Theme, and Text-Only JWM ==="
mkdir -p config/includes.chroot/etc/live/config.conf.d
cat << EOF > config/includes.chroot/etc/live/config.conf.d/10-user.conf
LIVE_USERNAME="$LIVE_USER"
LIVE_USER_FULLNAME="$DISTRO_NAME User"
LIVE_USER_DEFAULT_GROUPS="audio cdrom dip floppy video plugdev netdev powerdev scanner bluetooth sudo"
EOF

mkdir -p config/includes.chroot/etc/xdg/xdg-desktop-portal
cat << 'EOF' > config/includes.chroot/etc/xdg/xdg-desktop-portal/portals.conf
[preferred]
default=gtk
EOF

mkdir -p config/includes.chroot/etc/skel/.config/gtk-3.0
cat << 'EOF' > config/includes.chroot/etc/skel/.config/gtk-3.0/settings.ini
[Settings]
gtk-theme-name=Adwaita-dark
gtk-application-prefer-dark-theme=1
gtk-button-images=0
gtk-menu-images=0
EOF

mkdir -p config/includes.chroot/etc/skel/.config/gtk-4.0
cat << 'EOF' > config/includes.chroot/etc/skel/.config/gtk-4.0/settings.ini
[Settings]
gtk-application-prefer-dark-theme=1
EOF

mkdir -p config/includes.chroot/etc/jwm
cat << EOF > config/includes.chroot/etc/jwm/system.jwmrc
<?xml version="1.0"?>
<JWM>
  <StartupCommand>gnome-keyring-daemon --start --components=secrets &amp;</StartupCommand>
  <StartupCommand>lxpolkit &amp;</StartupCommand>
  <StartupCommand>/usr/local/bin/$TOOL_BINARY_NAME &amp;</StartupCommand>

  <RootMenu onroot="123">
    <Program label="$TOOL_NAME">/usr/local/bin/$TOOL_BINARY_NAME</Program>
    <Program label="Terminal">lxterminal</Program>
    <Program label="Firefox">firefox-esr</Program>
    <Program label="Wi-Fi Setup (nmtui)">lxterminal -e nmtui</Program>
    <Program label="Package Manager (Synaptic)">pkexec synaptic</Program>
    <Separator/>
    <Program label="Install OS to Hard Drive">pkexec calamares</Program>
    <Separator/>
    <Restart label="Reload Menu"/>
    <Program label="Reboot">systemctl reboot</Program>
    <Program label="Shut Down">systemctl poweroff</Program>
  </RootMenu>

  <Tray x="0" y="-1" height="28" autohide="off">
    <TrayButton label="[ Menu ]">root:1</TrayButton>
    <TaskList maxwidth="256" labeled="true"/>
    <Clock format="%Y-%m-%d %H:%M"/>
  </Tray>

  <Desktops width="1" height="1">
    <Background type="solid">#1E1E1E</Background>
  </Desktops>

  <WindowStyle>
    <Font>Sans-10:bold</Font>
    <Width>4</Width>
    <Height>22</Height>
    <Active>
      <Foreground>#FFFFFF</Foreground>
      <Background>#2B5B84</Background>
    </Active>
    <Inactive>
      <Foreground>#AAAAAA</Foreground>
      <Background>#252526</Background>
    </Inactive>
  </WindowStyle>

  <TrayStyle>
    <Font>Sans-10</Font>
    <Background>#1E1E1E</Background>
    <Foreground>#E0E0E0</Foreground>
  </TrayStyle>

  <MenuStyle>
    <Font>Sans-10</Font>
    <Foreground>#E0E0E0</Foreground>
    <Background>#252526</Background>
    <Active>
      <Foreground>#FFFFFF</Foreground>
      <Background>#2B5B84</Background>
    </Active>
  </MenuStyle>
</JWM>
EOF

echo "=== [6/7] Adding chroot setup hook for NetworkManager & Live Password ==="
mkdir -p config/hooks/normal
cat << EOF > config/hooks/normal/0100-setup-system.hook.chroot
#!/bin/sh
set -e

systemctl enable NetworkManager

mkdir -p /lib/live/config
cat << 'INNER_EOF' > /lib/live/config/9999-custom-password
#!/bin/sh
echo "$LIVE_USER:$LIVE_PASS" | chpasswd
echo "$LIVE_USER ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/live-user
chmod 0440 /etc/sudoers.d/live-user
INNER_EOF
chmod +x /lib/live/config/9999-custom-password
EOF
chmod +x config/hooks/normal/0100-setup-system.hook.chroot

echo "=== [7/7] Building the bootable ISO (this takes 5-15 minutes) ==="
sudo lb build

ISO_FILE=$(ls -1 *.iso | head -n 1)
sudo chown -R "$USER:$USER" "$WORK_DIR"
mv "$WORK_DIR/$ISO_FILE" "$OUTPUT_DIR/$ISO_FILE"

echo "=================================================================="
echo "BUILD COMPLETE!"
echo "ISO Location: $OUTPUT_DIR/$ISO_FILE"
echo "Live Login:   $LIVE_USER / (your chosen password)"
echo "=================================================================="
