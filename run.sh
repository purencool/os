#!/bin/bash
set -e

sudo apt update
sudo apt upgrade

if [ -s packages.txt ]; then
    echo "Installing packages..."
    xargs -r sudo apt install -y < packages.txt
fi

if [ -s remove.txt ]; then
    echo "Purging packages..."
    xargs -r sudo apt purge -y < remove.txt
    sudo apt autoremove -y
fi

echo "Done!"
