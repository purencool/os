find_system_jwm_cfg() {
  local candidate
  for candidate in /etc/jwm/system.jwmrc /usr/local/etc/system.jwmrc /etc/system.jwmrc; do
    if [[ -f "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

apply_jwm_hotkeys() {
  if [[ ! -f "$JWM_CFG" ]]; then
    local sys_cfg
    mkdir -p -- "$(dirname -- "$JWM_CFG")"
    if sys_cfg="$(find_system_jwm_cfg)"; then
      cp -- "$sys_cfg" "$JWM_CFG"
      echo "Initialized $JWM_CFG from $sys_cfg."
    else
      printf '<JWM>\n</JWM>\n' > "$JWM_CFG"
      echo "Created base $JWM_CFG."
    fi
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
