#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# PNCOS Incremental ISO Rebuilder (Git Pull + PHP 8.5 CLI + Cached Rebuild)
# ==============================================================================
WORK_DIR="$HOME/pncos-build"
OUTPUT_DIR="$HOME"
SRC_DIR="$HOME/pnc-src"
TOOL_BINARY_NAME="pncos"

# Configure your Git repository URL (or pass it as the 1st argument)
GIT_REPO_URL="${1:-https://github.com}"
GIT_BRANCH="${GIT_BRANCH:-main}"

# Construct Sury PHP URL safely so browser copy-paste never mangles it
PROTO="https://"
SURY_BASE="${PROTO}packages.sury.org/php"

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this script as a regular user with sudo privileges, not directly as root."
  exit 1
fi

# Verify that an initial full build workspace and package cache exist
if [[ ! -d "$WORK_DIR/cache" || ! -d "$WORK_DIR/config" ]]; then
  echo "ERROR: Build cache not found at $WORK_DIR."
  echo "Run ~/os/os.sh once first to initialize the workspace and download packages."
  exit 1
fi

# ==============================================================================
# [1/5] PULL LATEST PNC SOFTWARE FROM GIT
# ==============================================================================
echo "=== [1/5] Pulling latest PNC software from Git ==="
if [[ -d "$SRC_DIR/.git" ]]; then
  echo "Updating existing repository in $SRC_DIR..."
  git -C "$SRC_DIR" fetch origin
  git -C "$SRC_DIR" checkout "$GIT_BRANCH"
  git -C "$SRC_DIR" pull --ff-only origin "$GIT_BRANCH"
else
  echo "Cloning repository into $SRC_DIR..."
  git clone --branch "$GIT_BRANCH" "$GIT_REPO_URL" "$SRC_DIR"
fi

# ==============================================================================
# [2/5] STAGE PNC SOFTWARE INTO THE ISO OVERLAY
# ==============================================================================
echo "=== [2/5] Staging PNC software into ISO filesystem ==="
# Copy the full application directory into /opt/pncos inside the ISO
sudo rm -rf "$WORK_DIR/config/includes.chroot/opt/pncos"
mkdir -p "$WORK_DIR/config/includes.chroot/opt/pncos"
cp -a "$SRC_DIR/." "$WORK_DIR/config/includes.chroot/opt/pncos/"
rm -rf "$WORK_DIR/config/includes.chroot/opt/pncos/.git"

# Create a wrapper launcher in /usr/local/bin/pncos that runs your PHP 8.5 entrypoint
mkdir -p "$WORK_DIR/config/includes.chroot/usr/local/bin"
cat << 'EOF' > "$WORK_DIR/config/includes.chroot/usr/local/bin/pncos"
#!/usr/bin/env bash
# Launch your main PHP CLI script inside lxterminal (adjust index.php if needed)
if [[ -f "/opt/pncos/index.php" ]]; then
  exec lxterminal -t "PNCOS" -e bash -c 'php8.5 /opt/pncos/index.php; exec bash'
else
  exec lxterminal -t "PNCOS" -e bash -c 'php8.5 -v; echo "Place index.php in /opt/pncos/"; exec bash'
fi
EOF
chmod +x "$WORK_DIR/config/includes.chroot/usr/local/bin/pncos"

# ==============================================================================
# [3/5] CONFIGURE SURY PHP 8.5 REPOSITORY & PACKAGE LIST
# ==============================================================================
echo "=== [3/5] Configuring PHP 8.5 CLI in chroot ==="
mkdir -p "$WORK_DIR/config/archives"
curl -fsSL "${SURY_BASE}/apt.gpg" | gpg --dearmor > "$WORK_DIR/config/archives/sury-php.key.chroot"
cp "$WORK_DIR/config/archives/sury-php.key.chroot" "$WORK_DIR/config/archives/sury-php.key.binary"

printf "deb %s/ bookworm main\n" "$SURY_BASE" > "$WORK_DIR/config/archives/sury-php.list.chroot"
printf "deb %s/ bookworm main\n" "$SURY_BASE" > "$WORK_DIR/config/archives/sury-php.list.binary"

# Add PHP 8.5 CLI and common extensions (cached after first download)
cat << 'EOF' > "$WORK_DIR/config/package-lists/php85.list.chroot"
php8.5-cli
php8.5-curl
php8.5-mbstring
php8.5-xml
php8.5-zip
php8.5-sqlite3
EOF

# ==============================================================================
# [4/5] CLEAN PREVIOUS ISO & CHROOT (PRESERVING DOWNLOADED PACKAGE CACHE)
# ==============================================================================
echo "=== [4/5] Cleaning previous chroot & binary stages (keeping package cache) ==="
cd "$WORK_DIR"
sudo lb clean --binary
sudo lb clean --chroot

# ==============================================================================
# [5/5] RECOMPILE ISO & SAVE TO OUTPUT DIRECTORY
# ==============================================================================
echo "=== [5/5] Recompiling ISO from local cache ==="
sudo lb build

ISO_FILE=$(ls -1 *.iso | head -n 1)
TIMESTAMP=$(date +"%Y%m%d-%H%M")
SAVED_ISO="pncos-php85-${TIMESTAMP}.iso"

sudo chown -R "$USER:$USER" "$WORK_DIR"
mv "$WORK_DIR/$ISO_FILE" "$OUTPUT_DIR/$SAVED_ISO"

echo "=================================================================="
echo "INCREMENTAL REBUILD COMPLETE!"
echo "Saved ISO: $OUTPUT_DIR/$SAVED_ISO"
echo "=================================================================="
