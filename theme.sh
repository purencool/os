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

# Disable hibernate/sleep on AC power (screen open)
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing'

# Lock screen after 5 minutes idle
gsettings set org.gnome.desktop.session idle-delay 300
gsettings set org.gnome.desktop.screensaver lock-delay 0
gsettings set org.gnome.desktop.screensaver lock-enabled true

# Pomodoro UI
gnome-extensions enable pomodoro@arun.codito.in
gsettings set org.gnome.pomodoro.preferences enabled-plugins "['sounds', 'actions']"



echo "Theme applied!"
