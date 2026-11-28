
#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: Run agent_install.sh as root (e.g., sudo ./agent_install.sh)." >&2
  exit 1
fi

AGENT_USER="agent"
AGENT_HOME="/home/${AGENT_USER}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! id "${AGENT_USER}" &>/dev/null; then
  echo "Error: User '${AGENT_USER}' does not exist. Run install.sh first." >&2
  exit 1
fi

if ! command -v setfacl >/dev/null 2>&1; then
  apt-get update -y && apt-get install -y --no-install-recommends acl
fi

# Detect your personal login user (e.g., pnc)
ADMIN_USER="${SUDO_USER:-}"
if [[ -z "${ADMIN_USER}" || "${ADMIN_USER}" == "root" || "${ADMIN_USER}" == "${AGENT_USER}" ]]; then
  ADMIN_USER="$(awk -F: '$3 >= 1000 && $1 != "nobody" && $1 != "'"${AGENT_USER}"'" {print $1; exit}' /etc/passwd || true)"
fi

if [[ -z "${ADMIN_USER}" ]]; then
  echo "Error: Could not detect your personal login user." >&2
  exit 1
fi

echo "[1/5] Setting ${AGENT_HOME} ownership to ${ADMIN_USER}:${AGENT_USER}..."
chown "${ADMIN_USER}:${AGENT_USER}" "${AGENT_HOME}"
chmod 2750 "${AGENT_HOME}"
setfacl -b "${AGENT_HOME}"
setfacl -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:r-X" "${AGENT_HOME}"
setfacl -d -m "u:${ADMIN_USER}:rwX" "${AGENT_HOME}"

# Keep application workspace, venv, and Himalaya config visible/usable by both users
for app_dir in "${AGENT_HOME}/workspace" "${AGENT_HOME}/venv" "${AGENT_HOME}/.config" "${AGENT_HOME}/.config/himalaya"; do
  if [[ -d "${app_dir}" ]]; then
    chown -R "${ADMIN_USER}:${AGENT_USER}" "${app_dir}"
    chmod -R g+rwX "${app_dir}"
    setfacl -R -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:rwX" "${app_dir}"
    setfacl -R -d -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:rwX" "${app_dir}"
  fi
done

# GPG strictly requires ~/.gnupg to remain owned by 'agent' (0700) to avoid unsafe ownership errors
if [[ -d "${AGENT_HOME}/.gnupg" ]]; then
  chown -R "${AGENT_USER}:${AGENT_USER}" "${AGENT_HOME}/.gnupg"
  chmod 0700 "${AGENT_HOME}/.gnupg"
  setfacl -b "${AGENT_HOME}/.gnupg" || true
fi

echo "[2/5] Creating workflow directories (${ADMIN_USER}:${AGENT_USER}, backlog hidden from '${AGENT_USER}')..."
AGENT_DIRS=("next" "working" "review" "complete" "error")
for dir in "${AGENT_DIRS[@]}"; do
  install -d -m 2770 -o "${ADMIN_USER}" -g "${AGENT_USER}" "${AGENT_HOME}/${dir}"
  setfacl -b "${AGENT_HOME}/${dir}"
  setfacl -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:rwX" "${AGENT_HOME}/${dir}"
  setfacl -d -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:rwX" "${AGENT_HOME}/${dir}"
done

install -d -m 2770 -o "${ADMIN_USER}" -g "${AGENT_USER}" "${AGENT_HOME}/working/.state"
setfacl -b "${AGENT_HOME}/working/.state"
setfacl -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:rwX" "${AGENT_HOME}/working/.state"
setfacl -d -m "u:${ADMIN_USER}:rwX,g:${AGENT_USER}:rwX" "${AGENT_HOME}/working/.state"

# backlog: owned strictly by ${ADMIN_USER}:${ADMIN_USER} (0700) -> completely hidden from 'agent'
install -d -m 0700 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${AGENT_HOME}/backlog"
setfacl -b "${AGENT_HOME}/backlog"

echo "[3/5] Installing config.json and run_task.sh as ${ADMIN_USER}:${AGENT_USER}..."
CONFIG_FILE="${AGENT_HOME}/config.json"
if [[ ! -f "${CONFIG_FILE}" ]]; then
  cat <<'EOF' > "${CONFIG_FILE}"
{
  "max_attempts": 10,
  "poll_interval_seconds": 5,
  "task_runner": "/home/agent/run_task.sh",
  "notify_enabled": true,
  "notify_account": "primary",
  "notify_from": "primary@example.com",
  "notify_to": "you@example.com"
}
EOF
fi
chown "${ADMIN_USER}:${AGENT_USER}" "${CONFIG_FILE}"
chmod 0640 "${CONFIG_FILE}"
setfacl -b "${CONFIG_FILE}"

RUNNER_FILE="${AGENT_HOME}/run_task.sh"
if [[ ! -f "${RUNNER_FILE}" ]]; then
  cat <<'EOF' > "${RUNNER_FILE}"
#!/usr/bin/env bash
set -euo pipefail

TASK_PATH="$1"
ATTEMPT="$2"

echo "[$(date -Is)] Processing '${TASK_PATH}' (attempt ${ATTEMPT})..."

if [[ -d "${TASK_PATH}" ]]; then
  printf "Completed at %s on attempt %s\n" "$(date -Is)" "${ATTEMPT}" > "${TASK_PATH}/RESULT.txt"
else
  printf "\n--- Result (%s, attempt %s) ---\nCompleted successfully.\n" "$(date -Is)" "${ATTEMPT}" >> "${TASK_PATH}"
fi

exit 0
EOF
fi
chown "${ADMIN_USER}:${AGENT_USER}" "${RUNNER_FILE}"
chmod 0750 "${RUNNER_FILE}"
setfacl -b "${RUNNER_FILE}"

echo "[4/5] Installing watch.sh as ${ADMIN_USER}:${AGENT_USER}..."
if [[ -f "${SCRIPT_DIR}/watch.sh" ]]; then
  install -m 0750 -o "${ADMIN_USER}" -g "${AGENT_USER}" "${SCRIPT_DIR}/watch.sh" "${AGENT_HOME}/watch.sh"
  setfacl -b "${AGENT_HOME}/watch.sh"
else
  echo "Error: watch.sh not found alongside agent_install.sh in ${SCRIPT_DIR}." >&2
  exit 1
fi

touch "${AGENT_HOME}/watch.log"
chown "${ADMIN_USER}:${AGENT_USER}" "${AGENT_HOME}/watch.log"
chmod 0660 "${AGENT_HOME}/watch.log"
setfacl -b "${AGENT_HOME}/watch.log"

echo "[5/5] Enabling systemd service (agent-watch.service)..."
cat <<'EOF' > /etc/systemd/system/agent-watch.service
[Unit]
Description=AI Agent Task Watcher Service
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=agent
Group=agent
WorkingDirectory=/home/agent
Environment="HOME=/home/agent"
Environment="PATH=/home/agent/venv/bin:/usr/local/bin:/usr/bin:/bin"
ExecStart=/home/agent/watch.sh
Restart=always
RestartSec=5

NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ReadWritePaths=/home/agent
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now agent-watch.service

echo "================================================================="
echo "Permissions & watcher configured:"
echo " - ${AGENT_HOME} owned by ${ADMIN_USER}:${AGENT_USER} (hidden from other users)"
echo " - backlog/ owned by ${ADMIN_USER}:${ADMIN_USER} (0700 - hidden from '${AGENT_USER}')"
echo " - Active queues owned by ${ADMIN_USER}:${AGENT_USER} (2770)"
echo "================================================================="
