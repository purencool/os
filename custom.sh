#!/usr/bin/env bash
set -euo pipefail

# Docker + DDEV (CLI only, lightweight)
if ! command -v docker &> /dev/null; then
  echo "Setting up lightweight Docker Engine, Compose, and DDEV..."

  # 1. Create your workspace directory
  mkdir -p "$HOME/develop"

  # 2. Install base prerequisites
  sudo apt-get update
  sudo apt-get install -y ca-certificates curl gnupg

  # 3. Add Docker's official GPG key and repository
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://docker.com | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  sudo chmod a+r /etc/apt/keyrings/docker.gpg

  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://docker.com \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
    sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

  # 4. Install Docker Engine CLI, Compose plugin, and Buildx (required by DDEV)
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

  # 5. Allow running Docker without sudo
  sudo usermod -aG docker "$USER"

  # 6. Add DDEV's official GPG key and repository
  curl -fsSL https://packages.ddev.com/public/gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/ddev.gpg
  sudo chmod a+r /etc/apt/keyrings/ddev.gpg

  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/ddev.gpg] https://packages.ddev.com/public/deb/ubuntu \
    stable main" | \
    sudo tee /etc/apt/sources.list.d/ddev.list > /dev/null

  # 7. Install DDEV and mkcert (for local HTTPS)
  sudo apt-get update
  sudo apt-get install -y ddev
  mkcert -install

  echo "Done! Log out and back in (or run 'newgrp docker') so Docker group permissions take effect."
fi

# Flutter
if [[ ! -d "$HOME/develop" ]]; then
  mkdir -p ~/develop
  git clone https://github.com/flutter/flutter.git -b stable ~/develop/flutter
  echo 'export PATH="$HOME/develop/flutter/bin:$PATH"' >> ~/.bashrc
  echo 'export CHROME_EXECUTABLE=/usr/bin/chromium' >> ~/.bashrc
  source ~/.bashrc
  flutter doctor
fi

# Zed
curl -f https://zed.dev/install.sh | sh

# Brave
curl -fsS https://dl.brave.com/install.sh | sh

# Colloc8
curl -fsSL https://githubusercontent.com | bash


