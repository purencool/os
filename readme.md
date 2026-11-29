# Agent PNCOS

This is design to run a Agent client software autonomously in a VM or on hardware.

### 1. Create USB Installation Stick & Base OS Install
- Download the Debian Netboot (or minimal netinst) ISO image.
- Download or clone `ld.sh` on your existing machine and flash the ISO (this also creates a `PNCOS_REPO` partition on the USB drive with the repo pre-cloned):
  ```bash
  chmod +x ld.sh
  ./ld.sh /path/to/debian.iso
  # Follow the prompts to select your USB device
  ```
- Boot the target laptop from the USB stick.
- Complete the Debian installation with **base system utilities only (no desktop UI)**.

---

### 2. Run the Agent & System Setup Script
Log into your new Debian system as your regular user, switch to `root`, clone the repository, and run `install.sh`:

```bash
su -
apt-get update && apt-get install -y git
git clone [https://github.com/purencool/os.git](https://github.com/purencool/os.git)
cd os
exit
```

Run the installer with `root` privileges (creates the locked-down `agent` user, installs `sudo`, Himalaya CLI email client, Python venv, JWM + LightDM, firewall rules, and grants your admin user access to `/home/agent`):

```bash
cd ~/os
chmod +x install.sh
su - -c "cd $(pwd) && ./install.sh"
```

Installing packages after update.
```
xargs sudo apt install -y < packages.txt
```
