#!/usr/bin/env bash
set -euo pipefail

# Resolve target user (supports running as your admin user or via sudo)
if [[ "${EUID}" -eq 0 && -n "${SUDO_USER:-}" ]]; then
  TARGET_USER="${SUDO_USER}"
  TARGET_HOME="$(getent passwd "${TARGET_USER}" | cut -d: -f6)"
  SUDO_CMD=""
elif [[ "${EUID}" -ne 0 ]]; then
  TARGET_USER="${USER}"
  TARGET_HOME="${HOME}"
  SUDO_CMD="sudo"
else
  echo "Error: Run this script as your personal admin user (e.g., ./theme.sh), not root." >&2
  exit 1
fi

echo "[1/7] Installing dark GTK theme, icons, fonts, file manager, launcher, and battery tools..."
${SUDO_CMD} apt-get update -y
${SUDO_CMD} apt-get install -y --no-install-recommends \
  arc-theme \
  papirus-icon-theme \
  fonts-jetbrains-mono \
  fonts-dejavu-core \
  pcmanfm \
  rofi \
  cbatticon \
  acpi \
  python3

echo "[2/7] Styling LightDM login screen to match dark theme..."
if [[ -f /etc/lightdm/lightdm-gtk-greeter.conf ]]; then
  ${SUDO_CMD} cp /etc/lightdm/lightdm-gtk-greeter.conf "/etc/lightdm/lightdm-gtk-greeter.conf.bak.$(date +%Y%m%d%H%M%S)"
fi

${SUDO_CMD} tee /etc/lightdm/lightdm-gtk-greeter.conf >/dev/null <<'EOF'
[greeter]
theme-name=Arc-Dark
icon-theme-name=Papirus-Dark
font-name=DejaVu Sans 10
background=#1e1e2e
user-background=false
indicators=~host;~spacer;~clock;~spacer;~session;~power
clock-format=%a %d %b  %H:%M
EOF

echo "[3/7] Configuring GTK 2 & GTK 3 dark mode for '${TARGET_USER}'..."
mkdir -p "${TARGET_HOME}/.config/gtk-3.0"

cat <<'EOF' > "${TARGET_HOME}/.gtkrc-2.0"
gtk-theme-name="Arc-Dark"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="DejaVu Sans 10"
EOF

cat <<'EOF' > "${TARGET_HOME}/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
EOF

echo "[4/7] Styling LXTerminal with dark palette and JetBrains Mono..."
mkdir -p "${TARGET_HOME}/.config/lxterminal"

cat <<'EOF' > "${TARGET_HOME}/.config/lxterminal/lxterminal.conf"
[general]
fontname=JetBrains Mono 11
selchars=-A-Za-z0-9,./?%&#:_
scrollback=5000
bgcolor=rgb(30,30,46)
fgcolor=rgb(205,214,244)
palette_color_0=rgb(69,71,90)
palette_color_1=rgb(243,139,168)
palette_color_2=rgb(166,227,161)
palette_color_3=rgb(249,226,175)
palette_color_4=rgb(137,180,250)
palette_color_5=rgb(245,194,231)
palette_color_6=rgb(148,226,213)
palette_color_7=rgb(186,194,222)
palette_color_8=rgb(88,91,112)
palette_color_9=rgb(243,139,168)
palette_color_10=rgb(166,227,161)
palette_color_11=rgb(249,226,175)
palette_color_12=rgb(137,180,250)
palette_color_13=rgb(245,194,231)
palette_color_14=rgb(148,226,213)
palette_color_15=rgb(166,173,200)
color_preset=Custom
disallowbold=false
cursorblinks=true
cursorunderline=false
audiblebell=false
tabpos=top
geometry_columns=100
geometry_rows=30
hidescrollbar=false
hidemenubar=false
hideclosebutton=false
hidepointer=false
disablef10=false
disablealt=false
disableconfirm=false
EOF

echo "[5/7] Configuring centered Rofi application launcher..."
mkdir -p "${TARGET_HOME}/.config/rofi"

cat <<'EOF' > "${TARGET_HOME}/.config/rofi/config.rasi"
configuration {
    modi: "drun,run";
    show-icons: true;
    icon-theme: "Papirus-Dark";
    display-drun: "Apps";
    display-run: "Run";
    drun-display-format: "{name}";
    font: "JetBrains Mono 12";
}

* {
    bg: #1e1e2e;
    bg-alt: #181825;
    fg: #cdd6f4;
    accent: #89b4fa;
    border-col: #45475a;
    background-color: @bg;
    text-color: @fg;
}

window {
    location: center;
    anchor: center;
    width: 65%;
    height: 60%;
    border: 2px;
    border-color: @accent;
    background-color: @bg;
    padding: 20px;
}

mainbox {
    spacing: 16px;
    children: [ inputbar, listview ];
}

inputbar {
    background-color: @bg-alt;
    border: 1px;
    border-color: @border-col;
    padding: 12px 16px;
    spacing: 12px;
    children: [ prompt, entry ];
}

prompt {
    background-color: inherit;
    text-color: @accent;
}

entry {
    background-color: inherit;
    placeholder: "Type to search applications...";
    placeholder-color: #6c7086;
}

listview {
    columns: 3;
    lines: 6;
    spacing: 12px;
    cycle: true;
    dynamic: true;
    layout: vertical;
}

element {
    orientation: vertical;
    padding: 16px 10px;
    spacing: 8px;
}

element selected {
    background-color: @accent;
    text-color: #11111b;
}

element-icon {
    size: 48px;
    horizontal-align: 0.5;
    background-color: inherit;
}

element-text {
    horizontal-align: 0.5;
    background-color: inherit;
    text-color: inherit;
}
EOF

echo "[6/7] Building dark JWM theme, panel buttons, battery tray, and hotkeys (~/.jwmrc)..."
if [[ -f "${TARGET_HOME}/.jwmrc" ]]; then
  cp "${TARGET_HOME}/.jwmrc" "${TARGET_HOME}/.jwmrc.bak.$(date +%Y%m%d%H%M%S)"
fi

cp /etc/jwm/system.jwmrc "${TARGET_HOME}/.jwmrc"

TARGET_JWMRC="${TARGET_HOME}/.jwmrc" python3 - <<'EOF'
import os
import re
from pathlib import Path

cfg_path = Path(os.environ["TARGET_JWMRC"])
text = cfg_path.read_text()

# Remove existing visual style, tray, or background blocks from base system.jwmrc
for tag in ("WindowStyle", "TrayStyle", "TaskListStyle", "PagerStyle", "MenuStyle", "PopupStyle", "Tray", "Desktops"):
    text = re.sub(rf"<{tag}\b[^>]*>.*?</{tag}>", "", text, flags=re.DOTALL)
    text = re.sub(rf"<{tag}\b[^/]*/>", "", text, flags=re.DOTALL)

theme_block = """
    <!-- Autostart Battery Tray Indicator (guarded against duplicates on JWM restart) -->
    <StartupCommand>pgrep -x cbatticon >/dev/null || cbatticon -u 30 -c "lxterminal -e 'acpi -V; read -n 1'"</StartupCommand>

    <!-- Virtual Desktops & Solid Dark Wallpaper -->
    <Desktops width="4" height="1">
        <Background type="solid">#1e1e2e</Background>
    </Desktops>

    <!-- Bottom Taskbar / Tray -->
    <Tray x="0" y="-1" height="30" autohide="off" delay="1000">
        <TrayButton label=" Apps ">root:1</TrayButton>
        <Spacer width="4"/>
        <TrayButton label=" Term ">exec:lxterminal</TrayButton>
        <Spacer width="4"/>
        <TrayButton label=" Files ">exec:pcmanfm</TrayButton>
        <Spacer width="6"/>
        <Pager labeled="true"/>
        <Spacer width="6"/>
        <TaskList maxwidth="240"/>
        <Dock/>
        <Spacer width="8"/>
        <Clock format="%a %d %b  %H:%M">
            <Button mask="123">exec:lxterminal -e "cal -3; read -n 1"</Button>
        </Clock>
        <Spacer width="6"/>
    </Tray>

    <!-- Window Decorations -->
    <WindowStyle decorations="flat">
        <Font>DejaVu Sans-10:bold</Font>
        <Width>3</Width>
        <Height>24</Height>
        <Corner>0</Corner>
        <Foreground>#cdd6f4</Foreground>
        <Background>#181825</Background>
        <Outline>#313244</Outline>
        <Active>
            <Foreground>#11111b</Foreground>
            <Background>#89b4fa</Background>
            <Outline>#89b4fa</Outline>
        </Active>
    </WindowStyle>

    <!-- Tray & TaskList Styling -->
    <TrayStyle decorations="flat">
        <Font>DejaVu Sans-10</Font>
        <Background>#181825</Background>
        <Foreground>#cdd6f4</Foreground>
        <Outline>#313244</Outline>
        <Active>
            <Foreground>#cdd6f4</Foreground>
            <Background>#313244</Background>
        </Active>
    </TrayStyle>

    <TaskListStyle list="all" group="true">
        <Font>DejaVu Sans-9</Font>
        <Active>
            <Foreground>#11111b</Foreground>
            <Background>#89b4fa</Background>
        </Active>
        <Foreground>#bac2de</Foreground>
        <Background>#1e1e2e</Background>
    </TaskListStyle>

    <!-- Virtual Desktop Pager Styling -->
    <PagerStyle>
        <Outline>#45475a</Outline>
        <Foreground>#585b70</Foreground>
        <Background>#181825</Background>
        <Text>#cdd6f4</Text>
        <Active>
            <Foreground>#89b4fa</Foreground>
            <Background>#313244</Background>
        </Active>
    </PagerStyle>

    <!-- Application Menu Styling -->
    <MenuStyle decorations="flat">
        <Font>DejaVu Sans-10</Font>
        <Foreground>#cdd6f4</Foreground>
        <Background>#1e1e2e</Background>
        <Outline>#45475a</Outline>
        <Active>
            <Foreground>#11111b</Foreground>
            <Background>#89b4fa</Background>
        </Active>
    </MenuStyle>

    <!-- Tooltip Popup Styling -->
    <PopupStyle>
        <Font>DejaVu Sans-9</Font>
        <Foreground>#cdd6f4</Foreground>
        <Background>#181825</Background>
        <Outline>#89b4fa</Outline>
    </PopupStyle>

    <!-- Custom Hotkeys (4 = Super/Windows key, A = Alt, S = Shift) -->
    <Key mask="4" key="Return">exec:lxterminal</Key>
    <Key mask="4" key="e">exec:pcmanfm</Key>
    <Key mask="4" key="space">exec:rofi -show drun</Key>
    <Key mask="4" key="q">close</Key>
    <Key mask="4" key="m">maximize</Key>
    <Key mask="4" key="f">fullscreen</Key>
    <Key mask="4" key="Left">maxleft</Key>
    <Key mask="4" key="Right">maxright</Key>
    <Key mask="A" key="Tab">nextstacked</Key>
    <Key mask="4" key="1">desktop#1</Key>
    <Key mask="4" key="2">desktop#2</Key>
    <Key mask="4" key="3">desktop#3</Key>
    <Key mask="4" key="4">desktop#4</Key>
    <Key mask="4S" key="r">restart</Key>
"""

text = text.replace("</JWM>", theme_block + "\n</JWM>")
cfg_path.write_text(text)
EOF

# Ensure ownership belongs to TARGET_USER if invoked via sudo
if [[ "${EUID}" -eq 0 ]]; then
  chown -R "${TARGET_USER}:${TARGET_USER}" \
    "${TARGET_HOME}/.jwmrc" \
    "${TARGET_HOME}/.gtkrc-2.0" \
    "${TARGET_HOME}/.config/gtk-3.0" \
    "${TARGET_HOME}/.config/lxterminal" \
    "${TARGET_HOME}/.config/rofi"
fi

echo "[7/7] Validating JWM configuration and reloading..."
if [[ "${EUID}" -eq 0 ]]; then
  su - "${TARGET_USER}" -c "jwm -p"
else
  jwm -p
fi

if [[ -n "${DISPLAY:-}" ]]; then
  jwm -restart || true
fi

echo "================================================================="
echo "Theme applied successfully for '${TARGET_USER}'!"
echo " - Super + Space: Centered Rofi application launcher (65% x 60%)"
echo " - Panel Buttons: Apps | Term | Files (pcmanfm)"
echo " - LightDM Greeter: Arc-Dark / Papirus-Dark on #1e1e2e background"
echo " - Battery Tray: cbatticon active in JWM Dock"
echo "================================================================="
