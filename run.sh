#!/bin/bash
set -e

case "$1" in
  install|add)
    sudo apt update
    xargs -r sudo apt install -y < packages.txt
    ;;
  remove|purge)
    xargs -r sudo apt purge -y < remove.txt
    sudo apt autoremove -y
    ;;
  update)
    sudo apt update && sudo apt upgrade -y
    ;;
  *)
    echo "Usage: $0 {install|remove|update}"
    exit 1
    ;;
esac
