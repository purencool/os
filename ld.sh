#!/usr/bin/env bash
set -euo pipefail

WORK_DIR="$HOME/pncos-build"
ISO_PATH="${1:-}"

if [[ -z "$ISO_PATH" ]]; then
  ISO_PATH=$(ls -1t "$WORK_DIR"/*.iso "$HOME"/*.iso 2>/dev/null | head -n 1 || true)
fi

if [[ -z "$ISO_PATH" || ! -f "$ISO_PATH" ]]; then
  echo "ERROR: No ISO file found in $WORK_DIR (or $HOME). Pass the path as an argument:"
  echo "  $0 /path/to/your-image.iso"
  exit 1
fi

mapfile -t disks < <(lsblk -dn -o NAME,SIZE,TRAN,MODEL | awk '$1 !~ /^loop/ {print}')

if [[ ${#disks[@]} -eq 0 ]]; then
  echo "No disk devices detected."
  exit 1
fi

echo "Target ISO: $ISO_PATH"
echo ""
echo "Available disks:"
i=1
for d in "${disks[@]}"; do
  dev_name=$(awk '{print $1}' <<< "$d")
  mounts=$(lsblk -rn -o MOUNTPOINT "/dev/$dev_name" | paste -sd "," - || true)
  printf "  [%d] /dev/%-10s %s  (mounts: %s)\n" "$i" "$dev_name" "$(awk '{$1=""; sub(/^ +/, ""); print}' <<< "$d")" "${mounts:-none}"
  ((i++))
done

echo ""
read -r -p "Select disk number [1-${#disks[@]}] (or 'q' to quit): " choice
if [[ "$choice" == "q" || "$choice" == "Q" ]]; then
  echo "Cancelled."
  exit 0
fi

if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#disks[@]} )); then
  echo "Invalid selection."
  exit 1
fi

selected_dev="/dev/$(awk '{print $1}' <<< "${disks[$((choice-1))]}")"

echo ""
echo "WARNING: ALL DATA ON $selected_dev WILL BE DESTROYED!"
read -r -p "Type YES in capital letters to flash '$ISO_PATH' to $selected_dev: " confirm
if [[ "$confirm" != "YES" ]]; then
  echo "Confirmation did not match YES. Aborted."
  exit 1
fi

for part in $(lsblk -ln -o PATH "$selected_dev" | tail -n +2); do
  sudo umount "$part" 2>/dev/null || true
done

echo "Flashing $ISO_PATH to $selected_dev..."
sudo dd if="$ISO_PATH" of="$selected_dev" bs=4M status=progress conv=fsync
sync
echo "Done! Safely flashed $selected_dev."
