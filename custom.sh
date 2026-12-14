#!/usr/bin/env bash
set -euo pipefail

# Docker + DDEV (CLI only, lightweight)
if ! command -v docker &> /dev/null; then
  echo "Setting up lightweight Docker Engine, Compose, and DDEV..."

  # 1. Install base prerequisites
  sudo apt-get update
  sudo apt-get install -y ca-certificates curl gnupg

  # 2. Add Docker's official GPG key and repository
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://docker.com | sudo gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg
  sudo chmod a+r /etc/apt/keyrings/docker.gpg

  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://docker.com \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
    sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

  # 3. Install Docker Engine CLI, Compose plugin, and Buildx (required by DDEV)
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

  # 4. Allow running Docker without sudo
  sudo usermod -aG docker "$USER"

  # 5. Add DDEV's official GPG key and repository
  curl -fsSL https://ddev.com | sudo gpg --dearmor --yes -o /etc/apt/keyrings/ddev.gpg
  sudo chmod a+r /etc/apt/keyrings/ddev.gpg

  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/ddev.gpg] https://ddev.com * *" | \
    sudo tee /etc/apt/sources.list.d/ddev.list > /dev/null

  # 6. Install DDEV and mkcert (for local HTTPS)
  sudo apt-get update
  sudo apt-get install -y ddev
  mkcert -install

  echo "Done! Log out and back in (or run 'newgrp docker') so Docker group permissions take effect."
fi

# Flutter
if [[ ! -d "$HOME/develop/flutter" ]]; then
  mkdir -p "$HOME/develop"
  git clone https://github.com/flutter/flutter.git -b stable "$HOME/develop/flutter"
  echo 'export PATH="$HOME/develop/flutter/bin:$PATH"' >> ~/.bashrc
  echo 'export CHROME_EXECUTABLE=/usr/bin/chromium' >> ~/.bashrc
  export PATH="$HOME/develop/flutter/bin:$PATH"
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
  curl -fsSL https://githubusercontent.com | bash
fi
