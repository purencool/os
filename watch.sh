#!/usr/bin/env bash
set -euo pipefail

AGENT_HOME="/home/agent"
APP_DIR="${AGENT_HOME}/agent"
CONFIG_FILE="${APP_DIR}/config.json"

NEXT_DIR="${APP_DIR}/next"
WORKING_DIR="${APP_DIR}/working"
STATE_DIR="${WORKING_DIR}/.state"
REVIEW_DIR="${APP_DIR}/review"
ERROR_DIR="${APP_DIR}/error"
LOG_FILE="${APP_DIR}/watch.log"

mkdir -p "${NEXT_DIR}" "${WORKING_DIR}" "${STATE_DIR}" "${REVIEW_DIR}" "${ERROR_DIR}"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "${LOG_FILE}"
}

read_config() {
  if [[ -f "${CONFIG_FILE}" ]] && command -v jq >/dev/null 2>&1; then
    MAX_ATTEMPTS="$(jq -r '.max_attempts // 10' "${CONFIG_FILE}")"
    POLL_INTERVAL="$(jq -r '.poll_interval_seconds // 5' "${CONFIG_FILE}")"
    TASK_RUNNER="$(jq -r '.task_runner // "/home/agent/agent/run_task.sh"' "${CONFIG_FILE}")"
    NOTIFY_ENABLED="$(jq -r '.notify_enabled // true' "${CONFIG_FILE}")"
    NOTIFY_ACCOUNT="$(jq -r '.notify_account // "primary"' "${CONFIG_FILE}")"
    NOTIFY_TO="$(jq -r '.notify_to // ""' "${CONFIG_FILE}")"
    NOTIFY_FROM="$(jq -r '.notify_from // ""' "${CONFIG_FILE}")"
  else
    MAX_ATTEMPTS=10
    POLL_INTERVAL=5
    TASK_RUNNER="${APP_DIR}/run_task.sh"
    NOTIFY_ENABLED="false"
    NOTIFY_ACCOUNT="primary"
    NOTIFY_TO=""
    NOTIFY_FROM=""
  fi
}

send_notification() {
  local queue="$1"      # "review" or "error"
  local item_name="$2"
  local attempts="$3"
  local summary="$4"

  if [[ "${NOTIFY_ENABLED}" != "true" || -z "${NOTIFY_TO}" ]]; then
    return 0
  fi

  if ! command -v himalaya >/dev/null 2>&1; then
    log "Warning: himalaya not found; skipping email notification for '${item_name}'."
    return 0
  fi

  local host_name
  host_name="$(hostname -s 2>/dev/null || echo "agent-host")"

  local subject="[Agent:${host_name}] Task moved to ${queue^^}: ${item_name} (${attempts}/${MAX_ATTEMPTS})"
  local from_header=""
  if [[ -n "${NOTIFY_FROM}" ]]; then
    from_header="From: ${NOTIFY_FROM}"$'\n'
  fi

  set +e
  himalaya -a "${NOTIFY_ACCOUNT}" template send <<EOF >>"${LOG_FILE}" 2>&1
${from_header}To: ${NOTIFY_TO}
Subject: ${subject}

Task: ${item_name}
Destination: ${APP_DIR}/${queue}/${item_name}
Attempts: ${attempts} of ${MAX_ATTEMPTS}
Timestamp: $(date -Is)

Details:
${summary}
EOF
  local mail_rc=$?
  set -e

  if [[ ${mail_rc} -eq 0 ]]; then
    log "Sent ${queue} notification email for '${item_name}' to ${NOTIFY_TO}."
  else
    log "Warning: Failed to send Himalaya email for '${item_name}' (exit code ${mail_rc})."
  fi
}

get_attempts() {
  local state_file="$1"
  if [[ -f "${state_file}" ]]; then
    jq -r '.attempts // 0' "${state_file}" 2>/dev/null || echo 0
  else
    echo 0
  fi
}

write_state() {
  local state_file="$1"
  local attempts="$2"
  local max_attempts="$3"
  local status="$4"
  local last_error="$5"

  jq -n \
    --argjson attempts "${attempts}" \
    --argjson max_attempts "${max_attempts}" \
    --arg status "${status}" \
    --arg updated_at "$(date -Is)" \
    --arg last_error "${last_error}" \
    '{attempts: $attempts, max_attempts: $max_attempts, status: $status, updated_at: $updated_at, last_error: $last_error}' \
    > "${state_file}"
}

process_item() {
  local item_path="$1"
  local item_name
  item_name="$(basename "${item_path}")"

  local state_file="${STATE_DIR}/${item_name}.json"
  local run_log="${STATE_DIR}/${item_name}.log"
  local attempts
  attempts="$(get_attempts "${state_file}")"

  while (( attempts < MAX_ATTEMPTS )); do
    attempts=$((attempts + 1))
    log "Running '${item_name}' (attempt ${attempts}/${MAX_ATTEMPTS})..."
    write_state "${state_file}" "${attempts}" "${MAX_ATTEMPTS}" "working" ""

    set +e
    "${TASK_RUNNER}" "${item_path}" "${attempts}" >>"${run_log}" 2>&1
    rc=$?
    set -e

    if [[ ${rc} -eq 0 ]]; then
      log "Completed '${item_name}' on attempt ${attempts}/${MAX_ATTEMPTS}. Moving to review/."
      write_state "${state_file}" "${attempts}" "${MAX_ATTEMPTS}" "review" ""

      local tail_output
      tail_output="$(tail -n 20 "${run_log}" 2>/dev/null || echo "Completed successfully.")"

      mv -f "${item_path}" "${REVIEW_DIR}/${item_name}"
      mv -f "${state_file}" "${REVIEW_DIR}/.${item_name}.state.json" 2>/dev/null || true
      mv -f "${run_log}" "${REVIEW_DIR}/.${item_name}.log" 2>/dev/null || true

      send_notification "review" "${item_name}" "${attempts}" "${tail_output}"
      return 0
    fi

    log "Attempt ${attempts}/${MAX_ATTEMPTS} failed for '${item_name}' (exit code ${rc})."
    write_state "${state_file}" "${attempts}" "${MAX_ATTEMPTS}" "retrying" "Exit code ${rc}"

    if (( attempts >= MAX_ATTEMPTS )); then
      log "Task '${item_name}' reached ${attempts}/${MAX_ATTEMPTS} failed attempts (matches config.json max_attempts). Moving to error/."
      write_state "${state_file}" "${attempts}" "${MAX_ATTEMPTS}" "error" "Reached max_attempts (${MAX_ATTEMPTS}) with exit code ${rc}"

      local error_tail
      error_tail="$(tail -n 30 "${run_log}" 2>/dev/null || echo "Exit code ${rc}")"

      mv -f "${item_path}" "${ERROR_DIR}/${item_name}"
      mv -f "${state_file}" "${ERROR_DIR}/${item_name}.error.json" 2>/dev/null || true
      mv -f "${run_log}" "${ERROR_DIR}/${item_name}.error.log" 2>/dev/null || true

      send_notification "error" "${item_name}" "${attempts}" "${error_tail}"
      return 1
    fi

    sleep 2
  done
}

log "Watcher started (watching ${NEXT_DIR} and ${WORKING_DIR})."

while true; do
  read_config

  # 1. Resume any interrupted items already sitting in working/ (ignoring hidden .state files)
  shopt -s nullglob
  working_items=("${WORKING_DIR}"/*)
  shopt -u nullglob

  for w_item in "${working_items[@]}"; do
    [[ -e "${w_item}" ]] || continue
    process_item "${w_item}" || true
  done

  # 2. Pick up new requests from next/ and atomically move into working/
  shopt -s nullglob
  next_items=("${NEXT_DIR}"/*)
  shopt -u nullglob

  for n_item in "${next_items[@]}"; do
    [[ -e "${n_item}" ]] || continue
    name="$(basename "${n_item}")"
    dest="${WORKING_DIR}/${name}"

    if mv "${n_item}" "${dest}" 2>/dev/null; then
      log "Claimed '${name}' from next/ -> working/."
      process_item "${dest}" || true
    fi
  done

  sleep "${POLL_INTERVAL}"
done
