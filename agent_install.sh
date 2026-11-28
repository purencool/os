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

# Detect personal admin user (non-root, non-agent) so they retain full access
ADMIN_USER="${SUDO_USER:-}"
if [[ -z "${ADMIN_USER}" || "${ADMIN_USER}" == "root" || "${ADMIN_USER}" == "${AGENT_USER}" ]]; then
  ADMIN_USER="$(awk -F: '$3 >= 1000 && $1 != "nobody" && $1 != "'"${AGENT_USER}"'" {print $1; exit}' /etc/passwd || true)"
fi

if [[ -z "${ADMIN_USER}" ]]; then
  echo "Error: Could not detect a personal admin user." >&2
  exit 1
fi

echo "[1/4] Creating workflow directories in ${AGENT_HOME}..."
AGENT_DIRS=("next" "working" "review" "complete" "error")

for dir in "${AGENT_DIRS[@]}"; do
  install -d -m 2770 -o "${AGENT_USER}" -g "${AGENT_USER}" "${AGENT_HOME}/${dir}"
  if command -v setfacl >/dev/null 2>&1; then
    setfacl -R -m "g:${AGENT_USER}:rwX" "${AGENT_HOME}/${dir}"
    setfacl -R -d -m "g:${AGENT_USER}:rwX" "${AGENT_HOME}/${dir}"
  fi
done

# Internal state/log directory inside working for attempt tracking
install -d -m 2770 -o "${AGENT_USER}" -g "${AGENT_USER}" "${AGENT_HOME}/working/.state"

# Create 'backlog' owned strictly by the human admin user so 'agent' cannot see or access it
install -d -m 0700 -o "${ADMIN_USER}" -g "${ADMIN_USER}" "${AGENT_HOME}/backlog"
if command -v setfacl >/dev/null 2>&1; then
  setfacl -b "${AGENT_HOME}/backlog" || true
fi

echo "[2/4] Creating ${AGENT_HOME}/config.json..."
CONFIG_FILE="${AGENT_HOME}/config.json"
if [[ ! -f "${CONFIG_FILE}" ]]; then
  cat <<'EOF' > "${CONFIG_FILE}"
{
  "max_attempts": 10,
  "poll_interval_seconds": 5,
  "task_runner": "/home/agent/run_task.sh"
}
EOF
  chown "${AGENT_USER}:${AGENT_USER}" "${CONFIG_FILE}"
  chmod 0660 "${CONFIG_FILE}"
fi

echo "[3/4] Creating default task runner hook (${AGENT_HOME}/run_task.sh)..."
RUNNER_FILE="${AGENT_HOME}/run_task.sh"
if [[ ! -f "${RUNNER_FILE}" ]]; then
  cat <<'EOF' > "${RUNNER_FILE}"
#!/usr/bin/env bash
set -euo pipefail

# Arguments passed by watch.sh:
#   $1 = Full path to the task file or directory inside /home/agent/working
#   $2 = Current attempt number (1..max_attempts)
TASK_PATH="$1"
ATTEMPT="$2"

echo "[$(date -Is)] Processing '${TASK_PATH}' (attempt ${ATTEMPT})..."

# ---------------------------------------------------------------------------
# REPLACE THIS SECTION WITH YOUR AI AGENT / PYTHON / CLI INVOCATION
# Example:
#   /home/agent/venv/bin/python /home/agent/workspace/agent.py --task "${TASK_PATH}"
#
# Exit 0 on success -> watch.sh moves the task + result to /home/agent/review
# Exit non-zero on failure -> watch.sh increments attempt count (max 10 -> /home/agent/error)
# ---------------------------------------------------------------------------

if [[ -d "${TASK_PATH}" ]]; then
  printf "Completed at %s on attempt %s\n" "$(date -Is)" "${ATTEMPT}" > "${TASK_PATH}/RESULT.txt"
else
  printf "\n--- Result (%s, attempt %s) ---\nCompleted successfully.\n" "$(date -Is)" "${ATTEMPT}" >> "${TASK_PATH}"
fi

exit 0
EOF
  chown "${AGENT_USER}:${AGENT_USER}" "${RUNNER_FILE}"
  chmod 0770 "${RUNNER_FILE}"
fi

echo "[4/4] Installing watch.sh into ${AGENT_HOME}/watch.sh..."
if [[ -f "${SCRIPT_DIR}/watch.sh" ]]; then
  install -m 0770 -o "${AGENT_USER}" -g "${AGENT_USER}" "${SCRIPT_DIR}/watch.sh" "${AGENT_HOME}/watch.sh"
else
  echo "Note: Place watch.sh in ${AGENT_HOME}/watch.sh and run: chmod 0770 ${AGENT_HOME}/watch.sh"
fi

echo "================================================================="
echo "Agent workflow directories ready in ${AGENT_HOME}:"
echo " - backlog  (0700 ${ADMIN_USER} only - hidden from '${AGENT_USER}')"
echo " - next     (queue for incoming tasks)"
echo " - working  (active execution + .state attempt tracking)"
echo " - review   (completed outputs awaiting human inspection)"
echo " - complete (archive after human approval)"
echo " - error    (failed tasks after matching max_attempts in config.json)"
echo "================================================================="
