#!/usr/bin/env bash
set -euo pipefail

TEAM="${1:?Usage: spawn-worker.sh <team> <worker-id> [model] [provider]}"
WORKER_ID="${2:?Usage: spawn-worker.sh <team> <worker-id> [model] [provider]}"
MODEL="${3:-nvidia/nemotron-3-nano-30b-a3b}"
PROVIDER="${4:-openrouter}"

STATE_DIR=".omo/state/omo-piteam/${TEAM}"
WORKER_DIR="${STATE_DIR}/workers/${WORKER_ID}"
TASK_FILE="${WORKER_DIR}/task.json"
PANE_NAME="piteam-${TEAM}-${WORKER_ID}"
SKILL_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ ! -f "$TASK_FILE" ]]; then
  echo "ERROR: Task file not found: ${TASK_FILE}"
  exit 1
fi

mkdir -p "$WORKER_DIR"

SUBTASK=$(jq -r '.subtask' "$TASK_FILE")
OUTPUT_PATH=$(jq -r '.output_path' "$TASK_FILE")

SYSTEM_PROMPT="You are ${WORKER_ID} in team '${TEAM}'.

PROTOCOL: Follow the piworker skill instructions precisely.
- Initialize progress.json immediately
- Check mailbox every ~5 tool invocations: ${WORKER_DIR}/mailbox.json
- Report progress at milestones: ${WORKER_DIR}/progress.json
- Write final results to: ${OUTPUT_PATH}
- Update status when done: ${WORKER_DIR}/status.json
- BE EFFICIENT: Terse output, focus on task, no unnecessary commentary.

TASK: ${SUBTASK}"

MAILBOX_INIT='{"messages": []}'
if [[ ! -f "${WORKER_DIR}/mailbox.json" ]]; then
  echo "$MAILBOX_INIT" > "${WORKER_DIR}/mailbox.json"
fi

PROGRESS_INIT=$(jq -n \
  --arg wid "$WORKER_ID" \
  '{
    worker_id: $wid,
    status: "starting",
    progress_pct: 0,
    current_step: "Initializing",
    steps_completed: 0,
    steps_total: 0,
    last_update: (now | todate),
    errors: [],
    mailbox_ack: null
  }')
echo "$PROGRESS_INIT" > "${WORKER_DIR}/progress.json"

tmux has-session 2>/dev/null || tmux new-session -d -s piteam-main

if tmux list-windows -t piteam-main -F '#{window_name}' 2>/dev/null | grep -qx "$PANE_NAME"; then
  echo "Worker pane '${PANE_NAME}' already exists. Killing and respawning."
  tmux kill-window -t "piteam-main:${PANE_NAME}" 2>/dev/null || true
fi

tmux new-window -t piteam-main -n "$PANE_NAME" \
  "pi --provider '${PROVIDER}' --model '${MODEL}' \
   --append-system-prompt \"${SYSTEM_PROMPT}\" \
   --skill '${SKILL_DIR}/piworker-SKILL.md' \
   --no-context-files"

sleep 2

PID=$(tmux list-panes -t "piteam-main:${PANE_NAME}" -F '#{pane_pid}' 2>/dev/null || echo "unknown")

TASK_IDS_FILE="${STATE_DIR}/task-ids.json"
if [[ ! -f "$TASK_IDS_FILE" ]]; then
  echo '{}' > "$TASK_IDS_FILE"
fi

jq --arg wid "$WORKER_ID" \
   --arg pane "$PANE_NAME" \
   --arg pid "$PID" \
   '. + { ($wid): { pane_id: $pane, pid: $pid } }' \
   "$TASK_IDS_FILE" > "${TASK_IDS_FILE}.tmp" && mv "${TASK_IDS_FILE}.tmp" "$TASK_IDS_FILE"

echo "Spawned ${WORKER_ID} in pane '${PANE_NAME}' (PID: ${PID})"
