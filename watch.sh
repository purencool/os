#!/usr/bin/env bash
set -euo pipefail

AGENT_HOME="/home/agent"
CONFIG_FILE="${AGENT_HOME}/config.json"

NEXT_DIR="${AGENT_HOME}/next"
WORKING_DIR="${AGENT_HOME}/working"
STATE_DIR="${WORKING_DIR}/.state"
REVIEW_DIR="${AGENT_HOME}/review"
ERROR_DIR="${AGENT_HOME}/error"
LOG_FILE="${AGENT_HOME}/watch.log"

mkdir -p "${NEXT_DIR}" "${WORKING_DIR}" "${STATE_DIR}" "${REVIEW_DIR}" "${ERROR_DIR}"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "${LOG_FILE}"
}

read_config() {
  if [[ -f "${CONFIG_FILE}" ]] && command -v jq >/dev/null 2>&1; then
    MAX_ATTEMPTS="$(jq -r '.max_attempts // 10' "${CONFIG_FILE}")"
    POLL_INTERVAL="$(jq -r '.poll_interval_seconds // 5' "${CONFIG_FILE}")"
    TASK_RUNNER="$(jq -r '.task_runner // "/home/agent/run_task.sh"' "${CONFIG_FILE}")"
  else
    MAX_ATTEMPTS=10
    POLL_INTERVAL=5
    TASK_RUNNER="${AGENT_HOME}/run_task.sh"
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

      # Move task and its state/log metadata into review/
      mv -f "${item_path}" "${REVIEW_DIR}/${item_name}"
      mv -f "${state_file}" "${REVIEW_DIR}/.${item_name}.state.json" 2>/dev/null || true
      mv -f "${run_log}" "${REVIEW_DIR}/.${item_name}.log" 2>/dev/null || true
      return 0
    fi

    log "Attempt ${attempts}/${MAX_ATTEMPTS} failed for '${item_name}' (exit code ${rc})."
    write_state "${state_file}" "${attempts}" "${MAX_ATTEMPTS}" "retrying" "Exit code ${rc}"

    if (( attempts >= MAX_ATTEMPTS )); then
      log "Task '${item_name}' reached ${attempts}/${MAX_ATTEMPTS} failed attempts (matches config.json max_attempts). Moving to error/."
      write_state "${state_file}" "${attempts}" "${MAX_ATTEMPTS}" "error" "Reached max_attempts (${MAX_ATTEMPTS}) with exit code ${rc}"

      mv -f "${item_path}" "${ERROR_DIR}/${item_name}"
      mv -f "${state_file}" "${ERROR_DIR}/${item_name}.error.json" 2>/dev/null || true
      mv -f "${run_log}" "${ERROR_DIR}/${item_name}.error.log" 2>/dev/null || true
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
