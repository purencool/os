#!/usr/bin/env bash
set -euo pipefail

THEME="${APPLE_THEME:-auto}"          # auto | light | dark
ACCENT="${APPLE_ACCENT:-#007AFF}"
BLUR_PX="${APPLE_BLUR_PX:-24}"
PANEL_SELECTOR="${APPLE_PANEL_SELECTOR:-.apple-panel}"
JWM_CFG="${JWM_CFG:-$HOME/.jwmrc}"

# Default key binding specs (used by helper/status output or X11/app wrappers)
KEY_TOGGLE_THEME="${KEY_TOGGLE_THEME:-Mod+Shift+L}"
KEY_TOGGLE_PANEL="${KEY_TOGGLE_PANEL:-Mod+Backslash}"

read -r -d '' CUSTOM_JWM_KEYS <<'EOF' || true

    <!-- Custom Hotkeys (4 = Super/Windows key, A = Alt, S = Shift) -->
    <Key mask="4" key="Return">exec:lxterminal</Key>
    <Key mask="4" key="space">root:1</Key>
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
EOF

resolve_theme() {
  case "$THEME" in
    light|dark)
      printf '%s\n' "$THEME"
      ;;
    auto|*)
      if [[ "${GTK_THEME:-}" == *[Dd]ark* ]]; then
        printf 'dark\n'
      else
        printf 'light\n'
      fi
      ;;
  esac
}

print_palette() {
  local mode
  mode="$(resolve_theme)"

  if [[ "$mode" == "dark" ]]; then
    cat <<EOF
THEME_RESOLVED=dark
PANEL_BG="rgba(28, 28, 30, 0.72)"
PANEL_BORDER="rgba(255, 255, 255, 0.14)"
SURFACE_SUBTLE="rgba(120, 120, 128, 0.24)"
TEXT_PRIMARY="#F5F5F7"
TEXT_SECONDARY="#A1A1A6"
SEPARATOR="rgba(235, 235, 245, 0.16)"
ACCENT="$ACCENT"
BLUR="${BLUR_PX}px"
RADIUS_PANEL="20px"
RADIUS_CONTROL="10px"
PANEL_SELECTOR="$PANEL_SELECTOR"
KEY_TOGGLE_THEME="$KEY_TOGGLE_THEME"
KEY_TOGGLE_PANEL="$KEY_TOGGLE_PANEL"
EOF
  else
    cat <<EOF
THEME_RESOLVED=light
PANEL_BG="rgba(255, 255, 255, 0.72)"
PANEL_BORDER="rgba(255, 255, 255, 0.65)"
SURFACE_SUBTLE="rgba(120, 120, 128, 0.12)"
TEXT_PRIMARY="#1D1D1F"
TEXT_SECONDARY="#6E6E73"
SEPARATOR="rgba(60, 60, 67, 0.16)"
ACCENT="$ACCENT"
BLUR="${BLUR_PX}px"
RADIUS_PANEL="20px"
RADIUS_CONTROL="10px"
PANEL_SELECTOR="$PANEL_SELECTOR"
KEY_TOGGLE_THEME="$KEY_TOGGLE_THEME"
KEY_TOGGLE_PANEL="$KEY_TOGGLE_PANEL"
EOF
  fi
}

apply_jwm_hotkeys() {
  if [[ ! -f "$JWM_CFG" ]]; then
    echo "Error: JWM config not found at $JWM_CFG" >&2
    return 1
  fi

  if grep -q "exec:lxterminal" "$JWM_CFG"; then
    echo "JWM hotkeys already present in $JWM_CFG (skipping)."
    return 0
  fi

  if ! grep -q "</JWM>" "$JWM_CFG"; then
    echo "Error: Missing </JWM> closing tag in $JWM_CFG" >&2
    return 1
  fi

  cp -- "$JWM_CFG" "${JWM_CFG}.bak"

  # Use awk for literal multi-line replacement without sed delimiter/escape issues
  awk -v keys="$CUSTOM_JWM_KEYS" '
    {
      if (!inserted && index($0, "</JWM>") > 0) {
        sub("</JWM>", keys "\n</JWM>")
        inserted = 1
      }
      print
    }
  ' "$JWM_CFG" > "${JWM_CFG}.tmp"

  mv -- "${JWM_CFG}.tmp" "$JWM_CFG"
  echo "Updated $JWM_CFG (backup saved to ${JWM_CFG}.bak)."
}

main() {
  print_palette
  apply_jwm_hotkeys
}

main "$@"
