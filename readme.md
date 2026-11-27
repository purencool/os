# Building PNCOS

This guide walks through setting up a clean Debian host, building your custom live ISO (`PNCOS`), writing it to a USB drive, and testing or installing it.

---

## 1. Prerequisites & What You Need
* **Debian ISO:** Download the Debian `netinst` image (`amd64`) from the official Debian downloads page (for example, Debian 13.8.0 stable, or Debian 12 Bookworm if you want to keep your build script pinned to `bookworm`).
* **USB Drive:** A USB stick (4 GB or larger; 8 GB+ is comfortable) for installing Debian and later flashing your finished `PNCOS` ISO.
* **Custom App (Optional):** A compiled binary or script you want bundled into `/usr/local/bin/pncos`. If omitted, the build script generates a sample launcher script.

---

## 2. Install Debian on Your Build Machine
1. Flash the Debian ISO onto a USB drive and boot the target machine from it.
2. Follow the Debian installer prompts (language, location, keyboard, network, hostname, and user account).
3. At the **Software selection** (`tasksel`) screen:
   * Uncheck heavy desktop environments if you want a lean build host.
   * Keep **standard system utilities** (and **SSH server** if you want remote terminal access).
4. Finish installation and reboot into your new Debian system.
   * *Check:* Run `cat /etc/os-release` in a terminal to confirm you are running Debian.

---

## 3. Save and Prepare the Build & Flash Scripts
Create two scripts on your Debian host:

1. **`~/os.sh`** — Your `live-build` script (`lb config` with `--initsystem systemd`, `--apt-recommends false`, `isolinux` and `syslinux-common` in `minimal-system.list.chroot`, LightDM autologin, JWM menu/autostart, and `sudo lb build`).
2. **`~/ld.sh`** — Your standalone USB flasher script that lists disks with `lsblk`, lets you pick one, unmounts partitions on it, and writes the `.iso` with `dd`.

Make both scripts executable:

```bash
chmod +x ~/os.sh ~/ld.sh
