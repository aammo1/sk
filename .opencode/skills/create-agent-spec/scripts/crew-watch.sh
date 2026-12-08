#!/usr/bin/env bash
# crew-watch.sh — Event-driven watcher that wakes big-boss when workers finish.
#
# Real `hc events --json` output sample (captured during development):
#   Line 1 (initial snapshot):
#     {"channel":null,"seq":1316,"terminals":[{"address":"t2d","name":"big-boss","state":"live","status":{"app":"antigravity","state":"idle"},...}]}
#   Subsequent lines (JSON-RPC 2.0 event notifications):
#     {"jsonrpc":"2.0","method":"event","params":{"data":{"name":"probe-ev","state":"live","status":null,...},"seq":1318,"terminal":"t2t","type":"created"}}
#     {"jsonrpc":"2.0","method":"event","params":{"data":{"argv":["sleep","2"],"cwd":"/home/tal7a/Work/tries","name":"sleep","pid":47643},"seq":1320,"terminal":"t2t","type":"foreground"}}
#     {"jsonrpc":"2.0","method":"event","params":{"data":{"exit_code":0,"finished_ms":1796687483741,"reason":"exited","signal":null},"seq":1325,"terminal":"t2t","type":"finished"}}
#     {"jsonrpc":"2.0","method":"event","params":{"data":{},"seq":1328,"terminal":"t2t","type":"removed"}}
#
# Status changes emit type="status" for agent terminals; if `hc events` is
# unavailable or exits unexpectedly, the watcher falls back to polling `hc ls --json` every 5s.

set -euo pipefail

BOSS=""
WORKSPACE=""
ONCE=0
DRY_RUN=0
MIN_GAP=30

usage() {
  cat <<'EOF'
Usage: crew-watch.sh --boss <boss-name> --workspace <root> [--once] [--dry-run] [--min-gap 30]

Options:
  --boss <name>       Boss terminal name to notify (required)
  --workspace <root>  Workspace root containing agents/<name>/AGENT.md (required)
  --once              Process current worker states once, deliver, then exit
  --dry-run           Print messages prefixed with "DRY: ", never call hc send
  --min-gap <secs>    Minimum seconds between sends to boss (default: 30)
  -h, --help          Show this help
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --boss)
      [ "$#" -ge 2 ] || { echo "Error: --boss requires a value" >&2; exit 2; }
      BOSS="$2"
      shift 2
      ;;
    --workspace)
      [ "$#" -ge 2 ] || { echo "Error: --workspace requires a value" >&2; exit 2; }
      WORKSPACE="$2"
      shift 2
      ;;
    --once)
      ONCE=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --min-gap)
      [ "$#" -ge 2 ] || { echo "Error: --min-gap requires a value" >&2; exit 2; }
      MIN_GAP="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -z "$BOSS" ] || [ -z "$WORKSPACE" ]; then
  echo "Error: --boss and --workspace are required" >&2
  usage >&2
  exit 2
fi

if ! [[ "$MIN_GAP" =~ ^[0-9]+$ ]]; then
  echo "Error: --min-gap must be a non-negative integer" >&2
  exit 2
fi

if [ -z "${HC_TERMINAL_SOCKET:-}" ]; then
  echo "Error: HC_TERMINAL_SOCKET is not set; must run inside Herdr Desktop" >&2
  exit 3
fi

for cmd in hc jq sha1sum; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: required command not found: $cmd" >&2
    exit 1
  fi
done

if [ ! -d "$WORKSPACE" ]; then
  echo "Error: workspace directory does not exist: $WORKSPACE" >&2
  exit 2
fi
WORKSPACE="$(cd "$WORKSPACE" && pwd)"

STATE_DIR="$WORKSPACE/agents/.crew-watch"
STATE_FILE="$STATE_DIR/state.json"

log() {
  printf '[crew-watch %s] %s\n' "$(date +%H:%M:%S)" "$*" >&2
}

ensure_state_file() {
  mkdir -p "$STATE_DIR"
  if [ ! -s "$STATE_FILE" ]; then
    printf '{}\n' > "$STATE_FILE"
  fi
}

is_worker() {
  local name="$1"
  [ -n "$name" ] || return 1
  [ "$name" != "$BOSS" ] || return 1
  [ "$name" != "crew-watch" ] || return 1
  [ -f "$WORKSPACE/agents/$name/AGENT.md" ]
}

check_boss_alive() {
  local info state
  info="$(hc get "$BOSS" --json 2>/dev/null)" || return 1
  state="$(printf '%s' "$info" | jq -r '.state // empty' 2>/dev/null || true)"
  [ "$state" = "live" ]
}

boss_idle() {
  local info state
  info="$(hc get "$BOSS" --json 2>/dev/null)" || return 1
  state="$(printf '%s' "$info" | jq -r '.status.state // empty' 2>/dev/null || true)"
  [ "$state" = "idle" ]
}

last_signal() {
  hc read "$1" 2>/dev/null \
    | tr -d '\r' \
    | tail -n 60 \
    | grep -E '^[[:space:]]*(DONE|BLOCKED): ' \
    | tail -n 1 \
    | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' \
    || true
}

classify_worker() {
  local name="$1"
  local status="${2:-}"
  local sig path q check_path

  if [ "$status" = "blocked" ]; then
    printf 'WORKER NEEDS HUMAN: %s is waiting on an approval prompt' "$name"
    return 0
  fi

  sig="$(last_signal "$name")"
  if [[ "$sig" == DONE:\ * ]]; then
    path="${sig#DONE: }"
    path="$(printf '%s' "$path" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    if [[ "$path" == /* ]]; then
      check_path="$path"
      if [[ "$check_path" == "$WORKSPACE"/* ]] && [ -e "$check_path" ]; then
        printf 'WORKER DONE: %s → %s' "$name" "$path"
        return 0
      fi
    elif [ -n "$path" ] && [ -e "$WORKSPACE/$path" ]; then
      printf 'WORKER DONE: %s → %s' "$name" "$path"
      return 0
    fi
    printf 'WORKER IDLE: %s — no DONE/BLOCKED line, check: hc read %s' "$name" "$name"
    return 0
  fi

  if [[ "$sig" == BLOCKED:\ * ]]; then
    q="${sig#BLOCKED: }"
    printf 'WORKER BLOCKED: %s — %s' "$name" "$q"
    return 0
  fi

  printf 'WORKER IDLE: %s — no DONE/BLOCKED line, check: hc read %s' "$name" "$name"
}

hash_str() {
  printf '%s' "$1" | sha1sum | awk '{print $1}'
}

get_saved_hash() {
  local name="$1"
  ensure_state_file
  jq -r --arg k "$name" '.[$k] // empty' "$STATE_FILE" 2>/dev/null || true
}

save_hash() {
  local name="$1"
  local hash="$2"
  local tmp
  ensure_state_file
  tmp="${STATE_FILE}.tmp.$$"
  jq --arg k "$name" --arg v "$hash" '.[$k] = $v' "$STATE_FILE" > "$tmp"
  mv "$tmp" "$STATE_FILE"
}

# Queued messages keyed by worker name so repeated events for the same worker
# before delivery replace rather than duplicate.
declare -A QUEUED_MSG=()
declare -A QUEUED_HASH=()
declare -a QUEUED_ORDER=()

queue_worker() {
  local name="$1"
  local status="${2:-}"
  local msg hash prev_hash

  is_worker "$name" || return 0
  msg="$(classify_worker "$name" "$status")"
  hash="$(hash_str "$msg")"
  prev_hash="$(get_saved_hash "$name")"

  if [ "$hash" = "$prev_hash" ]; then
    return 0
  fi

  if [ "${QUEUED_HASH[$name]:-}" = "$hash" ]; then
    return 0
  fi

  if [ -z "${QUEUED_MSG[$name]+set}" ]; then
    QUEUED_ORDER+=("$name")
  fi
  QUEUED_MSG["$name"]="$msg"
  QUEUED_HASH["$name"]="$hash"
  log "queued $msg"
}

LAST_SEND_EPOCH=0

deliver_queue() {
  local force_dry="${1:-0}"
  local now payload="" name msg

  [ "${#QUEUED_ORDER[@]}" -gt 0 ] || return 0

  now="$(date +%s)"
  if [ "$force_dry" -eq 0 ]; then
    if ! boss_idle; then
      return 0
    fi
    if [ $((now - LAST_SEND_EPOCH)) -lt "$MIN_GAP" ]; then
      return 0
    fi
  fi

  for name in "${QUEUED_ORDER[@]}"; do
    msg="${QUEUED_MSG[$name]}"
    if [ -z "$payload" ]; then
      payload="CREW-WATCH: $msg"
    else
      payload="$payload | $msg"
    fi
  done

  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'DRY: %s\n' "$payload"
  else
    if ! hc send "$BOSS" "$payload" >/dev/null; then
      log "error: hc send to $BOSS failed; keeping queue"
      return 1
    fi
    log "sent $payload"
  fi

  for name in "${QUEUED_ORDER[@]}"; do
    save_hash "$name" "${QUEUED_HASH[$name]}"
  done

  QUEUED_MSG=()
  QUEUED_HASH=()
  QUEUED_ORDER=()
  LAST_SEND_EPOCH="$now"
}

# --once mode: inspect current live workers once, deliver, exit.
if [ "$ONCE" -eq 1 ]; then
  ensure_state_file
  if ! check_boss_alive; then
    log "boss '$BOSS' is not live; exiting"
    exit 0
  fi

  while IFS=$'\t' read -r name status; do
    [ -n "$name" ] || continue
    # Skip workers that are actively working
    [ "$status" = "working" ] && continue
    queue_worker "$name" "$status"
  done < <(hc ls --json | jq -r '.terminals[]? | [(.name // ""), (.status // "")] | @tsv')

  if [ "$DRY_RUN" -eq 1 ]; then
    deliver_queue 1
  else
    deliver_queue 0
  fi
  exit 0
fi

# Streaming / daemon mode
declare -A TERM_NAME=()
declare -A TERM_STATUS=()
declare -A TERM_STATE=()

EVENTS_FD_OPEN=0
cleanup() {
  if [ "$EVENTS_FD_OPEN" -eq 1 ]; then
    exec 3<&- 2>/dev/null || true
    EVENTS_FD_OPEN=0
  fi
}
trap cleanup EXIT
trap 'log "received signal; exiting"; exit 0' INT TERM

handle_event_line() {
  local line="$1"
  [ -n "$line" ] || return 0

  # Snapshot line has .terminals array
  if [[ "$line" == *'"terminals":'* ]] && [[ "$line" != *'"jsonrpc":'* ]]; then
    while IFS=$'\t' read -r addr name state status; do
      [ -n "$addr" ] || continue
      TERM_NAME["$addr"]="$name"
      TERM_STATE["$addr"]="$state"
      TERM_STATUS["$addr"]="$status"
    done < <(printf '%s' "$line" | jq -r '.terminals[]? | [.address, (.name // ""), (.state // ""), (.status.state // "")] | @tsv' 2>/dev/null || true)
    return 0
  fi

  local ev_type addr
  ev_type="$(printf '%s' "$line" | jq -r '.params.type // empty' 2>/dev/null || true)"
  [ -n "$ev_type" ] || return 0

  case "$ev_type" in
    created)
      IFS=$'\t' read -r addr name state status < <(
        printf '%s' "$line" | jq -r '[.params.terminal, (.params.data.name // ""), (.params.data.state // ""), (.params.data.status.state // "")] | @tsv' 2>/dev/null || true
      )
      if [ -n "$addr" ]; then
        TERM_NAME["$addr"]="$name"
        TERM_STATE["$addr"]="$state"
        TERM_STATUS["$addr"]="$status"
      fi
      ;;
    status)
      addr="$(printf '%s' "$line" | jq -r '.params.terminal // empty' 2>/dev/null || true)"
      [ -n "$addr" ] || return 0
      local new_status prev_status name
      new_status="$(printf '%s' "$line" | jq -r '.params.data.status.state // .params.data.state // empty' 2>/dev/null || true)"
      if [ -z "$new_status" ]; then
        new_status="$(hc get "$addr" --json 2>/dev/null | jq -r '.status.state // empty' 2>/dev/null || true)"
      fi
      name="${TERM_NAME[$addr]:-}"
      if [ -z "$name" ]; then
        name="$(hc get "$addr" --json 2>/dev/null | jq -r '.name // empty' 2>/dev/null || true)"
        TERM_NAME["$addr"]="$name"
      fi
      prev_status="${TERM_STATUS[$addr]:-}"
      TERM_STATUS["$addr"]="$new_status"

      if [ "$prev_status" = "working" ] && { [ "$new_status" = "idle" ] || [ "$new_status" = "done" ] || [ "$new_status" = "blocked" ]; }; then
        queue_worker "$name" "$new_status"
      fi
      ;;
    finished)
      addr="$(printf '%s' "$line" | jq -r '.params.terminal // empty' 2>/dev/null || true)"
      [ -n "$addr" ] || return 0
      local name="${TERM_NAME[$addr]:-}"
      local prev_state="${TERM_STATE[$addr]:-}"
      TERM_STATE["$addr"]="finished"
      if [ "$prev_state" = "live" ] && [ -n "$name" ]; then
        queue_worker "$name" "${TERM_STATUS[$addr]:-}"
      fi
      ;;
    removed)
      addr="$(printf '%s' "$line" | jq -r '.params.terminal // empty' 2>/dev/null || true)"
      if [ -n "$addr" ]; then
        unset 'TERM_NAME[$addr]' 'TERM_STATUS[$addr]' 'TERM_STATE[$addr]' 2>/dev/null || true
      fi
      ;;
    *)
      ;;
  esac
}

poll_once() {
  local -A seen_live=()
  local addr name state status prev_status

  while IFS=$'\t' read -r addr name state status; do
    [ -n "$addr" ] || continue
    seen_live["$addr"]=1
    prev_status="${TERM_STATUS[$addr]:-}"
    TERM_NAME["$addr"]="$name"
    TERM_STATE["$addr"]="$state"
    TERM_STATUS["$addr"]="$status"

    if [ "$prev_status" = "working" ] && { [ "$status" = "idle" ] || [ "$status" = "done" ] || [ "$status" = "blocked" ]; }; then
      queue_worker "$name" "$status"
    fi
  done < <(hc ls --json | jq -r '.terminals[]? | [.address, (.name // ""), (.state // ""), (.status // "")] | @tsv')

  for addr in "${!TERM_STATE[@]}"; do
    if [ "${TERM_STATE[$addr]}" = "live" ] && [ -z "${seen_live[$addr]+set}" ]; then
      name="${TERM_NAME[$addr]:-}"
      TERM_STATE["$addr"]="finished"
      [ -n "$name" ] && queue_worker "$name" "${TERM_STATUS[$addr]:-}"
    fi
  done
}

run_polling_fallback() {
  log "falling back to 5s hc ls polling"
  while true; do
    if ! check_boss_alive; then
      log "boss '$BOSS' is no longer live; exiting"
      exit 0
    fi
    poll_once
    deliver_queue 0 || true
    sleep 5
  done
}

ensure_state_file
log "started (boss=$BOSS, workspace=$WORKSPACE, min_gap=$MIN_GAP, dry_run=$DRY_RUN)"

if exec 3< <(hc events --json 2>/dev/null); then
  EVENTS_FD_OPEN=1
else
  run_polling_fallback
fi

LAST_CHECK_SECS=-5

while true; do
  if [ $((SECONDS - LAST_CHECK_SECS)) -ge 5 ]; then
    if ! check_boss_alive; then
      log "boss '$BOSS' is no longer live; exiting"
      exit 0
    fi
    deliver_queue 0 || true
    LAST_CHECK_SECS=$SECONDS
  fi

  if IFS= read -r -t 5 line <&3; then
    handle_event_line "$line"
    while IFS= read -r -t 0.05 line <&3; do
      handle_event_line "$line"
    done
    if [ "${#QUEUED_ORDER[@]}" -gt 0 ] && [ $((SECONDS - LAST_CHECK_SECS)) -ge 5 ]; then
      if check_boss_alive; then
        deliver_queue 0 || true
      fi
      LAST_CHECK_SECS=$SECONDS
    fi
  else
    rc=$?
    if [ "$rc" -le 128 ]; then
      # EOF from hc events
      cleanup
      run_polling_fallback
    fi
  fi
done
