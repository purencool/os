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

Reboot into the LightDM graphical login screen once installation finishes:

```bash
su - -c "reboot"
```

---

### 3. Apply Desktop Theme, Panel Tools & Keybindings
After logging into JWM with your personal admin account, open a terminal (`LXTerminal`) and run `theme.sh`:

```bash
cd ~/os
chmod +x theme.sh
./theme.sh
```

**What `theme.sh` configures:**
- **Dark Theme & Fonts:** `Arc-Dark` GTK theme, `Papirus-Dark` icons, `#1e1e2e` dark slate desktop background, and `JetBrains Mono` in `LXTerminal`.
- **LightDM Login Screen:** Matches the `#1e1e2e` dark theme and `Arc-Dark` greeter.
- **Taskbar & Tray:** Adds **Apps**, **Term** (`lxterminal`), and **Files** (`pcmanfm`) buttons, a 4-workspace pager, clock, and a live battery percentage icon (`cbatticon` / `acpi`).

---

### 4. JWM Keybindings

| Shortcut | Action | Description |
| :--- | :--- | :--- |
| **Super + Enter** | `exec:lxterminal` | Open a new terminal window |
| **Super + E** | `exec:pcmanfm` | Open the file manager |
| **Super + Space** | `root:1` | Open the main application menu |
| **Super + Q** | `close` | Close the active window |
| **Super + M** | `maximize` | Toggle maximize on the active window |
| **Super + F** | `fullscreen` | Toggle fullscreen mode |
| **Super + Left / Right** | `maxleft` / `maxright` | Snap active window to the left or right half of the screen |
| **Alt + Tab** | `nextstacked` | Cycle through open windows |
| **Super + 1–4** | `desktop#1`–`#4` | Switch between virtual desktops 1 through 4 |
| **Super + Shift + R** | `restart` | Reload `~/.jwmrc` after making configuration edits |
