#!/usr/bin/env bash
set -euo pipefail

TEAM="${1:?Usage: monitor.sh <team_name> [interval_seconds]}"
INTERVAL="${2:-15}"
STATE_DIR=".omo/state/omo-piteam/${TEAM}"
MANIFEST="${STATE_DIR}/manifest.json"
TASK_IDS="${STATE_DIR}/task-ids.json"
ERRORS_FILE="${STATE_DIR}/errors.json"
STATUS_FILE="${STATE_DIR}/status.json"

if [[ ! -f "$MANIFEST" ]]; then
  echo "ERROR: Team '${TEAM}' not found."
  exit 1
fi

WORKER_COUNT=$(jq -r '.worker_count' "$MANIFEST")

if [[ ! -f "$ERRORS_FILE" ]]; then
  echo '[]' > "$ERRORS_FILE"
fi

STALLED_THRESHOLD=$((INTERVAL * 3))

get_iso_time() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }

check_worker() {
  local worker_id="$1"
  local progress_file="${STATE_DIR}/workers/${worker_id}/progress.json"
  local status_file="${STATE_DIR}/workers/${worker_id}/status.json"

  if [[ ! -f "$progress_file" ]]; then
    echo "pending|0|0"
    return
  fi

  local status progress last_update
  status=$(jq -r '.status // "unknown"' "$progress_file")
  progress=$(jq -r '.progress_pct // 0' "$progress_file")
  last_update=$(jq -r '.last_update // "1970-01-01T00:00:00Z"' "$progress_file")

  if [[ -f "$status_file" ]]; then
    local final_status
    final_status=$(jq -r '.status // ""' "$status_file")
    if [[ -n "$final_status" && "$final_status" != "running" && "$final_status" != "starting" ]]; then
      status="$final_status"
    fi
  fi

  local stalled=0
  if [[ "$status" == "running" ]]; then
    local now_epoch last_epoch
    now_epoch=$(date -d "$(get_iso_time)" +%s 2>/dev/null || echo 0)
    last_epoch=$(date -d "$last_update" +%s 2>/dev/null || echo 0)
    local diff=$(( now_epoch - last_epoch ))
    if [[ $diff -gt $STALLED_THRESHOLD ]]; then
      stalled=1
    fi
  fi

  echo "${status}|${progress}|${stalled}"
}

update_team_status() {
  local pending=0 running=0 done=0 failed_count=0

  for i in $(seq 1 "$WORKER_COUNT"); do
    local worker_id="worker-${i}"
    IFS='|' read -r status progress stalled <<< "$(check_worker "$worker_id")"

    case "$status" in
      pending|starting)  ((pending++)) ;;
      running|paused)    ((running++)) ;;
      done)              ((done++)) ;;
      failed)            ((failed_count++)) ;;
    esac
  done

  jq -n \
    --argjson p "$pending" \
    --argjson r "$running" \
    --argjson d "$done" \
    --argjson f "$failed_count" \
    '{pending: $p, in_progress: $r, completed: $d, failed: $f}' \
    > "$STATUS_FILE"
}

check_stalled_and_act() {
  for i in $(seq 1 "$WORKER_COUNT"); do
    local worker_id="worker-${i}"
    IFS='|' read -r status progress stalled <<< "$(check_worker "$worker_id")"

    if [[ "$stalled" -eq 1 ]]; then
      local pane_id
      pane_id=$(jq -r --arg wid "$worker_id" '.[$wid].pane_id // ""' "$TASK_IDS")

      if [[ -n "$pane_id" ]]; then
        jq --arg wid "$worker_id" \
           --arg msg "Worker stalled for >${STALLED_THRESHOLD}s — no progress update" \
           --arg ts "$(get_iso_time)" \
           '. + [{worker_id: $wid, error: $msg, timestamp: $ts}]' \
           "$ERRORS_FILE" > "${ERRORS_FILE}.tmp" && mv "${ERRORS_FILE}.tmp" "$ERRORS_FILE"

        echo "STALLED: ${worker_id} — no progress update for ${STALLED_THRESHOLD}s"
        echo "Pane: ${pane_id} — consider: tmux kill-pane -t '${pane_id}'"
      fi
    fi
  done
}

check_all_done() {
  for i in $(seq 1 "$WORKER_COUNT"); do
    local worker_id="worker-${i}"
    IFS='|' read -r status progress stalled <<< "$(check_worker "$worker_id")"
    if [[ "$status" != "done" && "$status" != "failed" ]]; then
      return 1
    fi
  done
  return 0
}

echo "Monitoring team '${TEAM}' (${WORKER_COUNT} workers, interval: ${INTERVAL}s)"

while true; do
  update_team_status
  check_stalled_and_act

  pending=$(jq -r '.pending' "$STATUS_FILE")
  running=$(jq -r '.in_progress' "$STATUS_FILE")
  completed=$(jq -r '.completed' "$STATUS_FILE")
  failed=$(jq -r '.failed' "$STATUS_FILE")

  echo "[$(date +%H:%M:%S)] pending:${pending} running:${running} done:${completed} failed:${failed}"

  for i in $(seq 1 "$WORKER_COUNT"); do
    local worker_id="worker-${i}"
    IFS='|' read -r status progress stalled <<< "$(check_worker "$worker_id")"
    local flag=""
    [[ "$stalled" -eq 1 ]] && flag=" [STALLED]"
    echo "  ${worker_id}: ${status} ${progress}%${flag}"
  done

  if check_all_done; then
    echo "ALL WORKERS COMPLETE"
    jq '.status = "completed"' "$MANIFEST" > "${MANIFEST}.tmp" && mv "${MANIFEST}.tmp" "$MANIFEST"
    break
  fi

  sleep "$INTERVAL"
done
