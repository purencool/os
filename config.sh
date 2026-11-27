#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# [2/2] PNCOS Configuration & Fast Rebuilder (Theme + User/Pass + Cached ISO)
# ==============================================================================
WORK_DIR="$HOME/pncos-build"
OUTPUT_DIR="$HOME"
DISTRO_NAME="PNCOS"
TOOL_NAME="PNCOS"
TOOL_BINARY_NAME="pncos"

LIVE_USER="${LIVE_USER:-pnc}"
LIVE_PASS="${LIVE_PASS:-}"

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this script as a regular user with sudo privileges, not directly as root."
  exit 1
fi

if [[ ! -d "$WORK_DIR/cache" || ! -d "$WORK_DIR/config" ]]; then
  echo "ERROR: Base build workspace not found at $WORK_DIR."
  echo "Run ~/os/os.sh first to create the base OS and package cache."
  exit 1
fi

# Prompt for Live USB Username and Password
read -r -p "Enter Live USB username [default: $LIVE_USER]: " input_user
LIVE_USER="${input_user:-$LIVE_USER}"

while [[ -z "$LIVE_PASS" ]]; do
  read -r -s -p "Enter Live USB password for '$LIVE_USER': " LIVE_PASS
  echo ""
  if [[ -z "$LIVE_PASS" ]]; then
    echo "Password cannot be empty."
  fi
done

cd "$WORK_DIR"

echo "=== [1/4] Configuring Live Username, Password & Sudo Privileges ==="
# Update boot parameters in config/binary with the chosen username
sed -i "s|boot=live components[^\"]*|boot=live components username=$LIVE_USER quiet splash|g" config/binary

# Configure live-config username & groups
mkdir -p config/includes.chroot/etc/live/config.conf.d
cat << EOF > config/includes.chroot/etc/live/config.conf.d/10-user.conf
LIVE_USERNAME="$LIVE_USER"
LIVE_USER_FULLNAME="$DISTRO_NAME User"
LIVE_USER_DEFAULT_GROUPS="audio cdrom dip floppy video plugdev netdev powerdev scanner bluetooth sudo"
EOF

# Create chroot hook to apply the custom password & passwordless sudo at boot
mkdir -p config/hooks/normal
cat << EOF > config/hooks/normal/0200-user-credentials.hook.chroot
#!/bin/sh
set -e

mkdir -p /lib/live/config
cat << 'INNER_EOF' > /lib/live/config/9999-custom-password
#!/bin/sh
echo "$LIVE_USER:$LIVE_PASS" | chpasswd
echo "$LIVE_USER ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/live-user
chmod 0440 /etc/sudoers.d/live-user
INNER_EOF
chmod +x /lib/live/config/9999-custom-password
EOF
chmod +x config/hooks/normal/0200-user-credentials.hook.chroot

echo "=== [2/4] Applying Dark Theme, XDG Portals & Text-Only JWM ==="
# Route XDG Desktop Portals (FileChooser, OpenURI) to GTK under JWM
mkdir -p config/includes.chroot/etc/xdg/xdg-desktop-portal
cat << 'EOF' > config/includes.chroot/etc/xdg/xdg-desktop-portal/portals.conf
[preferred]
default=gtk
EOF

# Global Dark Theme & Icon-Free Menus/Buttons via /etc/skel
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

# Text-only JWM configuration (Dark colors, no icons)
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

echo "=== [3/4] Cleaning chroot & binary stages (keeping downloaded package cache) ==="
sudo lb clean --binary
sudo lb clean --chroot

echo "=== [4/4] Recompiling configured ISO from local cache ==="
sudo lb build

ISO_FILE=$(ls -1 *.iso | head -n 1)
FINAL_ISO="pncos-configured.iso"

sudo chown -R "$USER:$USER" "$WORK_DIR"
cp "$WORK_DIR/$ISO_FILE" "$OUTPUT_DIR/$FINAL_ISO"

echo "=================================================================="
echo "CONFIGURATION & REBUILD COMPLETE!"
echo "Configured ISO: $OUTPUT_DIR/$FINAL_ISO (and in $WORK_DIR/$ISO_FILE)"
echo "Live Login:     $LIVE_USER / (your chosen password)"
echo "=================================================================="
