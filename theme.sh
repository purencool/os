#!/usr/bin/env bash
set -euo pipefail

echo "Applying theme settings..."

# Modern GNOME & libadwaita apps
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'

# Legacy GTK3 apps
gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'

# Icon and cursor themes
gsettings set org.gnome.desktop.interface icon-theme 'Adwaita'
gsettings set org.gnome.desktop.interface cursor-theme 'Adwaita'

# GNOME Shell top bar / overview (applies only if User Themes extension schema is available)
if gsettings list-schemas | grep -q "org.gnome.shell.extensions.user-theme"; then
  gsettings set org.gnome.shell.extensions.user-theme name 'Adwaita-dark'
fi

# Pomodoro UI
gnome-extensions enable pomodoro@arun.codito.in
gsettings set org.gnome.pomodoro.preferences enabled-plugins "['sounds', 'actions']"



echo "Theme applied!"
