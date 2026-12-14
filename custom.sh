#!/usr/bin/env bash
set -euo pipefail

FLUTTER_VERSION="3.50.3"
INSTALL_DIR="$HOME/develop"
FLUTTER_URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
PATH_EXPORT='export PATH="$HOME/develop/flutter/bin:$PATH"'

# Docker (CLI only, lightweight)
if ! command -v docker &> /dev/null; then
  echo "Installing Docker Engine, Compose, and Buildx..."
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
fi

# DDEV 
if ! command -v ddev &> /dev/null; then
  sudo apt-get update && sudo apt-get install -y curl libnss3-tools
  curl -fsSL https://ddev.com | bash
  mkcert -install
fi

# Flutter
if [[ ! -d "$HOME/develop/flutter" ]]; then
  echo "1. Installing required system packages..."
  sudo apt-get update -y
  sudo apt-get install -y curl git unzip xz-utils zip libglu1-mesa

  echo "2. Creating target directory at $INSTALL_DIR..."
  mkdir -p "$INSTALL_DIR"

  if [ -d "$INSTALL_DIR/flutter" ]; then
    echo "Existing Flutter installation found at $INSTALL_DIR/flutter. Removing it before clean install..."
    rm -rf "$INSTALL_DIR/flutter"
  fi

  echo "3. Downloading and extracting Flutter ${FLUTTER_VERSION}..."
  curl -fL "$FLUTTER_URL" | tar -xJ -C "$INSTALL_DIR"

  echo "4. Adding Flutter to PATH..."
  SHELL_RC="$HOME/.bashrc"
  if [ -n "${ZSH_VERSION:-}" ] || [[ "$SHELL" == *"zsh"* ]]; then
    SHELL_RC="$HOME/.zshrc"
  fi

  if ! grep -Fq "$PATH_EXPORT" "$SHELL_RC" 2>/dev/null; then
    echo "$PATH_EXPORT" >> "$SHELL_RC"
    echo "Added Flutter PATH export to $SHELL_RC"
  else
    echo "Flutter PATH export already present in $SHELL_RC"
  fi

  export PATH="$INSTALL_DIR/flutter/bin:$PATH"

  echo "5. Running flutter doctor..."
  flutter doctor
fi

# Zed
if ! command -v zed &> /dev/null; then
  curl -f https://zed.dev/install.sh | sh
fi

# Brave
if ! command -v brave-browser &> /dev/null; then
  curl -fsS https://dl.brave.com/install.sh | sh
fi

# Colloc8
if ! command -v colloc8 &> /dev/null; then
  curl -fsSL https://raw.githubusercontent.com/colloc8/app/refs/heads/main/install.sh | bash
fi
