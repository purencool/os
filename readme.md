# Agent PNCOS

### Create USB installation stick and original installation
- Download Debian Netboot installation
- Install USB to create installation
- Download or clone Id.sh
```
chomod +x ld.sh
ld.sh /path/to/os
// Follow the prompts
```
- Reboot your computer into USB
- Install Debian base only with no UI
  
### Installation script after original install
```
su
apt-get install git
git clone https://github.com/os.git
cd os
chmod +x install.sh
su - -c "cd $(pwd) && ./install.sh"

```
