#!/usr/bin/env bash
set -euo pipefail

# Flutter
mkdir -p ~/develop
git clone https://github.com/flutter/flutter.git -b stable ~/develop/flutter
echo 'export PATH="$HOME/develop/flutter/bin:$PATH"' >> ~/.bashrc
echo 'export CHROME_EXECUTABLE=/usr/bin/chromium' >> ~/.bashrc
source ~/.bashrc

flutter doctor

# Zed
curl -f https://zed.dev/install.sh | sh
