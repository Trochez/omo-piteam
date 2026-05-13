#!/usr/bin/env bash
# ============================================================================
# omo-piteam Dashboard — Live worker status display
# ============================================================================
# Usage: dashboard.sh <team_name> [interval_seconds]
#
# Displays real-time progress of all Pi Agent workers in a team.
# Reads progress.json files from worker state directories.
# Press 'q' to exit.
# ============================================================================

set -euo pipefail

TEAM="${1:?Usage: dashboard.sh <team_name> [interval_seconds]}"
INTERVAL="${2:-15}"
STATE_DIR=".omo/state/omo-piteam/${TEAM}"
MANIFEST="${STATE_DIR}/manifest.json"

# Validate team exists
if [[ ! -f "$MANIFEST" ]]; then
  echo "ERROR: Team '${TEAM}' not found. No manifest at ${MANIFEST}"
  exit 1
fi

# Extract team metadata
WORKER_COUNT=$(jq -r '.worker_count' "$MANIFEST")
MODEL=$(jq -r '.model // "nvidia/nemotron-3-nano-30b-a3b"' "$MANIFEST")
TEAM_STATUS=$(jq -r '.status' "$MANIFEST")

# Short model name for display
SHORT_MODEL=$(echo "$MODEL" | sed 's|.*/||' | cut -c1-20)

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# Track previous state for change-only updates
PREV_STATE_FILE="/tmp/piteam-dash-${TEAM}.prev"

cleanup() {
  rm -f "$PREV_STATE_FILE"
  tput cnorm  # Show cursor
  exit 0
}
trap cleanup INT TERM

tput civis  # Hide cursor

get_worker_status() {
  local worker_id="$1"
  local progress_file="${STATE_DIR}/workers/${worker_id}/progress.json"
  local mailbox_file="${STATE_DIR}/workers/${worker_id}/mailbox.json"
  local status_file="${STATE_DIR}/workers/${worker_id}/status.json"

  if [[ ! -f "$progress_file" ]]; then
    echo "pending|0|Waiting to start|0"
    return
  fi

  local status progress step errors unread
  status=$(jq -r '.status // "unknown"' "$progress_file")
  progress=$(jq -r '.progress_pct // 0' "$progress_file")
  step=$(jq -r '.current_step // "unknown"' "$progress_file" | cut -c1-20)
  errors=$(jq -r '.errors // [] | length' "$progress_file")

  # Override status from status.json if it exists
  if [[ -f "$status_file" ]]; then
    local final_status
    final_status=$(jq -r '.status // ""' "$status_file")
    if [[ -n "$final_status" && "$final_status" != "running" ]]; then
      status="$final_status"
    fi
  fi

  # Count unread mailbox messages
  unread=0
  if [[ -f "$mailbox_file" ]]; then
    unread=$(jq -r '.messages // [] | map(select(.read == false)) | length' "$mailbox_file")
  fi

  echo "${status}|${progress}|${step}|${unread}|${errors}"
}

format_status() {
  local status="$1"
  case "$status" in
    done)    echo -e "${GREEN}done${NC}   " ;;
    failed)  echo -e "${RED}failed${NC} " ;;
    running) echo -e "${YELLOW}running${NC}" ;;
    paused)  echo -e "${BLUE}paused${NC} " ;;
    starting)echo -e "${CYAN}start${NC}  " ;;
    pending) echo -e "pending" ;;
    *)       echo -e "???    " ;;
  esac
}

format_progress_bar() {
  local pct="$1"
  local width=10
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))
  local bar=""
  for ((i=0; i<filled; i++)); do bar+="█"; done
  for ((i=0; i<empty; i++)); do bar+="░"; done
  echo "${bar} ${pct}%"
}

# Main loop
while true; do
  clear

  # Header
  echo -e "${BOLD}╔════════════════════════════════════════════════════════════════╗${NC}"
  echo -e "${BOLD}║${NC} PiTeam Dashboard: ${CYAN}${TEAM}${NC} | Workers: ${WORKER_COUNT} | Model: ${SHORT_MODEL} | Status: ${TEAM_STATUS}"
  echo -e "${BOLD}╠═══════════╦══════════╦════════════════╦════════════════╦═════════╣${NC}"
  printf "${BOLD}║%-11s║%-10s║%-16s║%-16s║%-9s║${NC}\n" "Worker" "Status" "Progress" "Step" "Mailbox"
  echo -e "${BOLD}╠═══════════╬══════════╬════════════════╬════════════════╬═════════╣${NC}"

  all_done=true
  any_failed=false

  for i in $(seq 1 "$WORKER_COUNT"); do
    worker_id="worker-${i}"
    IFS='|' read -r status progress step unread errors <<< "$(get_worker_status "$worker_id")"

    formatted_status=$(format_status "$status")
    progress_bar=$(format_progress_bar "$progress")

  # Error indicator
  err_indicator=""
    if [[ "$errors" -gt 0 ]]; then
      err_indicator=" ${RED}!${errors}${NC}"
    fi

    # Mailbox indicator
    mailbox_str="${unread} msg"
    if [[ "$unread" -gt 0 ]]; then
      mailbox_str="${YELLOW}${unread} NEW${NC}"
    fi

    printf "║%-11s║" "$worker_id"
    printf "%-10s║" "$formatted_status"
    printf "%-16s║" "$progress_bar$err_indicator"
    printf "%-16s║" "$step"
    printf "%-9s║\n" "$mailbox_str"

    if [[ "$status" != "done" && "$status" != "failed" ]]; then
      all_done=false
    fi
    if [[ "$status" == "failed" ]]; then
      any_failed=true
    fi
  done

  echo -e "${BOLD}╚═══════════╩══════════╩════════════════╩════════════════╩═════════╝${NC}"

  # Footer
  timestamp=$(date +"%H:%M:%S")
  echo -e "Last refresh: ${timestamp} | Interval: ${INTERVAL}s | Press q to exit"

  if $all_done; then
    echo -e "\n${GREEN}${BOLD}ALL WORKERS COMPLETE${NC}"
    if $any_failed; then
      echo -e "${RED}Some workers failed — check errors.json${NC}"
    fi
    echo "Dashboard exiting..."
    cleanup
  fi

  # Wait for interval or keypress
  read -t "$INTERVAL" -n 1 -r key 2>/dev/null || true
  if [[ "${key:-}" == "q" ]]; then
    cleanup
  fi
done
