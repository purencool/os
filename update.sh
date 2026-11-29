#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE}")" && pwd)"
cd "${SCRIPT_DIR}"

echo "Exporting manually installed packages..."
apt-mark showmanual | sort -u > packages.txt

# Check if anything actually changed (including remove.txt or install.sh edits)
if git diff --quiet && git diff --cached --quiet && [[ -z "$(git ls-files --others --exclude-standard)" ]]; then
  echo "No package or script changes detected. Repository is already up to date."
  exit 0
fi

echo ""
echo "Changes detected:"
git status -s
git diff packages.txt

echo ""
git add packages.txt remove.txt install.sh update.sh
git commit -m "Update package list ($(date '+%Y-%m-%d %H:%M'))"
git push

echo "Repository updated and pushed!"
