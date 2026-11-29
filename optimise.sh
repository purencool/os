#!/usr/bin/env bash

# Exit immediately if a command exits with a non-zero status
set -e

echo "Starting Debian + GNOME System Optimization..."

# Ensure the script is run with sudo/root privileges for system tweaks
if [ "$EUID" -ne 0 ]; then
  echo "Please run this script with sudo: sudo ./optimize_debian_gnome.sh"
  exit 1
fi

# Capture the actual non-root username to apply GNOME desktop settings properly
REAL_USER=${SUDO_USER:-$(whoami)}
USER_ID=$(id -u "$REAL_USER")

echo "[1/6] Updating package lists and installing ZRAM + preload..."
apt-get update -qq
# zram-tools compresses RAM to prevent slow disk swapping
# preload caches frequently used application binaries into RAM
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq zram-tools preload

echo "[2/6] Configuring ZRAM (50% of RAM with zstd compression)..."
cat <<EOF > /etc/default/zramswap
ALGO=zstd
PERCENT=50
PRIORITY=100
EOF
systemctl enable --now zramswap.service

echo "[3/6] Tuning Linux Kernel memory and network parameters..."
cat <<EOF > /etc/sysctl.d/99-debian-desktop-opt.conf
# Prioritize keeping applications in RAM over swapping to disk
vm.swappiness=10
# Retain directory/inode caches in memory longer for faster file browsing
vm.vfs_cache_pressure=50
# Improve disk write responsiveness and prevent system freezes during large file copies
vm.dirty_background_ratio=5
vm.dirty_ratio=10
# Enable Google BBR congestion control for faster, lower-latency networking
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
EOF
sysctl --system > /dev/null

echo "[4/6] Enabling weekly SSD TRIM..."
systemctl enable --now fstrim.timer

echo "[5/6] Optimizing GNOME Desktop responsiveness for user: $REAL_USER..."
# Run gsettings as the logged-in desktop user via their D-Bus session
sudo -u "$REAL_USER" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_ID/bus" bash << 'EOF'
# Disable window animations for instant opening/closing
gsettings set org.gnome.desktop.interface enable-animations false

# Limit Tracker (file indexer) so it doesn't spike CPU/disk on battery or heavy load
gsettings set org.freedesktop.Tracker3.Miner.Files crawling-interval -2
gsettings set org.freedesktop.Tracker3.Miner.Files enable-monitors false

# Prevent GNOME Software from constantly running heavy background downloads
gsettings set org.gnome.software download-updates false
EOF

echo "[6/6] Cleaning up unused APT packages and old journal logs..."
apt-get autoremove -y -qq
apt-get autoclean -y -qq
journalctl --vacuum-time=7d > /dev/null 2>&1

echo "--------------------------------------------------------"
echo "Optimization complete! Reboot your PC to apply all changes."
