#!/usr/bin/env bash
set -euo pipefail

# Snap and Flatpack
sudo apt install -y snapd flatpak flatpak-builder

# Snap packages
sudo snap install snapcraft --classic

# Flatpak runtime
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub org.freedesktop.Sdk//23.08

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
