
#!/usr/bin/env bash
set -euo pipefail

WORK_DIR="$HOME/pncos-build"
REPO_URL="https://github.com/purencool/os.git"
ISO_PATH="${1:-}"

if ! command -v git >/dev/null 2>&1; then
  echo "ERROR: 'git' is required to clone $REPO_URL. Install it first (e.g., sudo apt install git)."
  exit 1
fi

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

echo "Target ISO:  $ISO_PATH"
echo "Target Repo: $REPO_URL"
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
read -r -p "Type YES in capital letters to flash '$ISO_PATH' and add repo to $selected_dev: " confirm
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
sudo partprobe "$selected_dev" 2>/dev/null || true
sudo udevadm settle

# Move backup GPT header to end of USB drive if the ISO uses GPT
pttype=$(sudo blkid -s PTTYPE -o value "$selected_dev" 2>/dev/null || true)
if [[ "$pttype" == "gpt" ]] && command -v sgdisk >/dev/null 2>&1; then
  sudo sgdisk -e "$selected_dev" >/dev/null
  sudo partprobe "$selected_dev" 2>/dev/null || true
  sudo udevadm settle
fi

# Record existing ISO partitions before adding the data partition
mapfile -t existing_parts < <(lsblk -ln -o PATH "$selected_dev" | tail -n +2)

echo "Creating data partition in remaining USB space..."
echo ",,L" | sudo sfdisk --append --no-reread "$selected_dev" >/dev/null
sudo partprobe "$selected_dev"
sudo udevadm settle

# Detect the newly created partition (works for /dev/sdX3, /dev/nvme0n1p3, etc.)
new_part=""
for part in $(lsblk -ln -o PATH "$selected_dev" | tail -n +2); do
  is_old=0
  for old in "${existing_parts[@]}"; do
    if [[ "$part" == "$old" ]]; then
      is_old=1
      break
    fi
  done
  if [[ "$is_old" -eq 0 ]]; then
    new_part="$part"
    break
  fi
done

if [[ -z "$new_part" || ! -b "$new_part" ]]; then
  echo "ERROR: Could not detect the newly created partition on $selected_dev."
  exit 1
fi

echo "Formatting $new_part as ext4 (label: PNCOS_REPO)..."
sudo mkfs.ext4 -F -q -L "PNCOS_REPO" "$new_part"

MOUNT_DIR=$(mktemp -d)
cleanup() {
  sudo umount "$MOUNT_DIR" 2>/dev/null || true
  rmdir "$MOUNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

sudo mount "$new_part" "$MOUNT_DIR"
sudo chown "$(id -u):$(id -g)" "$MOUNT_DIR"

echo "Cloning $REPO_URL onto $new_part..."
git clone "$REPO_URL" "$MOUNT_DIR/os"

sync
sudo umount "$MOUNT_DIR"
rmdir "$MOUNT_DIR"
trap - EXIT

echo "Done! Safely flashed $selected_dev and cloned repo to $new_part (/os)."
