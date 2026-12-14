#!/usr/bin/env bash
set -euo pipefail

#!/usr/bin/env bash
set -euo pipefail

# Docker (CLI only, lightweight)
if ! command -v docker &> /dev/null; then
  echo "Installing Docker Engine, Compose, and Buildx..."
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
fi

# DDEV 
if ! command -v ddev &> /dev/null; then
  echo "Installing DDEV..."
  sudo apt-get update && sudo apt-get install -y curl
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://ddev.com | gpg --dearmor | sudo tee /etc/apt/keyrings/ddev.gpg > /dev/null
  sudo chmod a+r /etc/apt/keyrings/ddev.gpg
  echo "deb [signed-by=/etc/apt/keyrings/ddev.gpg] https://ddev.com * *" | sudo tee /etc/apt/sources.list.d/ddev.list > /dev/null
  sudo apt-get update && sudo apt-get install -y ddev
  mkcert -install
fi

# Flutter
if [[ ! -d "$HOME/develop/flutter" ]]; then
  mkdir -p "$HOME/develop"
  git clone https://github.com -b stable "$HOME/develop/flutter"
  echo 'export PATH="$HOME/develop/flutter/bin:$PATH"' >> ~/.bashrc
  echo 'export CHROME_EXECUTABLE=/usr/bin/chromium' >> ~/.bashrc
  export PATH="$HOME/develop/flutter/bin:$PATH"
  flutter doctor
fi

# Zed
if ! command -v zed &> /dev/null; then
  curl -f https://zed.dev | sh
fi

# Brave
if ! command -v brave-browser &> /dev/null; then
  curl -fsS https://brave.com | sh
fi

# Colloc8
if ! command -v colloc8 &> /dev/null; then
  curl -fsSL https://githubusercontent.com | bash
fi
