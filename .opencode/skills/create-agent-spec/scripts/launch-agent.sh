#!/usr/bin/env bash
set -euo pipefail

# Deterministic Herdr Desktop launcher for create-agent-spec.
# Verified `herdr-app ls` shape:
#   {"spaces":[{"id":"sp...","tabs":[{"id":"adopt:tb:t2d","name":"big-boss","terminals":[{"terminal":"t2d","pane":"adopt:p:t2d","status":"idle"}]}]}]}
# Verified `hc run --json` shape:
#   {"address":"t2s","agent":"true","cwd":"/home/tal7a/Work/tries","name":"probe-x","parent":"t2m","state":"live","turn":0}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HERDR_APP="${HERDR_APP:-$HOME/.local/bin/herdr-app}"
NAME="" WS="" ROLE="" HARNESS="" TIER="" PROFILE="" RAW_CMD=""
USE_WORKTREE=0 DRY_RUN=0

usage() {
  echo "Usage: launch-agent.sh --name <agent> --workspace <root> [--role <role>] [--harness agy|claude|codex|opencode] [--tier 1|2|3] [--profile boss|writer|ops|analyst|builder] [--worktree] [--cmd \"<cmd>\"] [--dry-run]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --name) NAME="${2:-}"; shift 2 ;;
    --workspace) WS="${2:-}"; shift 2 ;;
    --role) ROLE="${2:-}"; shift 2 ;;
    --harness) HARNESS="${2:-}"; shift 2 ;;
    --tier) TIER="${2:-}"; shift 2 ;;
    --profile) PROFILE="${2:-}"; shift 2 ;;
    --worktree) USE_WORKTREE=1; shift ;;
    --cmd) RAW_CMD="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown argument: $1" >&2; usage ;;
  esac
done

[ -n "$NAME" ] && [ -n "$WS" ] || usage
[[ "$NAME" =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || { echo "Invalid agent name: $NAME" >&2; exit 2; }
[ -d "$WS" ] || { echo "Workspace not found: $WS" >&2; exit 2; }
WS="$(cd "$WS" && pwd)"
AGENT_DIR="$WS/agents/$NAME"
[ -f "$AGENT_DIR/AGENT.md" ] || { echo "Missing $AGENT_DIR/AGENT.md" >&2; exit 2; }

if PLACEHOLDERS="$(grep -Rn "{{" "$AGENT_DIR" 2>/dev/null)"; then
  echo "unresolved placeholders:" >&2
  echo "$PLACEHOLDERS" >&2
  exit 2
fi

ROLE="${ROLE:-$NAME}"
if [ -n "${HC_TERMINAL_SOCKET:-}" ] && command -v hc >/dev/null 2>&1; then RUNTIME="desktop"
elif [ "${HERDR_ENV:-}" = "1" ] && command -v herdr >/dev/null 2>&1; then RUNTIME="tui"
else RUNTIME="outside"; fi

[ "$RUNTIME" = "tui" ] && { echo "Herdr TUI detected: follow references/herdr-tui.md" >&2; exit 6; }

SPACE_ID="" CALLER_HARNESS=""
if [ "$RUNTIME" = "desktop" ] && [ -n "${HC_TERMINAL_ID:-}" ]; then
  CALLER_JSON="$(hc get "$HC_TERMINAL_ID" --json 2>/dev/null || true)"
  if [ -n "$CALLER_JSON" ]; then
    SPACE_ID="$(printf '%s' "$CALLER_JSON" | jq -r '.labels["herdr.space"] // empty' 2>/dev/null || true)"
    CALLER_HARNESS="$(printf '%s' "$CALLER_JSON" | jq -r '.foreground.name // empty' 2>/dev/null || true)"
  fi
fi

if [ -z "$HARNESS" ]; then
  case "$CALLER_HARNESS" in agy|claude|codex|opencode) HARNESS="$CALLER_HARNESS" ;; *) HARNESS="agy" ;; esac
fi
case "$HARNESS" in agy|claude|codex|opencode) ;; *) echo "Unsupported harness: $HARNESS" >&2; exit 2 ;; esac

if [ -z "$TIER" ]; then
  case "$ROLE" in
    big-boss) TIER=1 ;;
    ads-creator|copywriter|order-ops|support-agent|video-producer|chief-of-staff) TIER=3 ;;
    *) TIER=2 ;;
  esac
fi
case "$TIER" in 1|2|3) ;; *) echo "Invalid tier: $TIER" >&2; exit 2 ;; esac

if [ -z "$PROFILE" ]; then
  case "$ROLE" in
    big-boss) PROFILE="boss" ;;
    builder) PROFILE="builder" ;;
    analyst|qa-reviewer) PROFILE="analyst" ;;
    order-ops|support-agent|chief-of-staff) PROFILE="ops" ;;
    *) PROFILE="writer" ;;
  esac
fi
case "$PROFILE" in boss|writer|ops|analyst|builder) ;; *) echo "Invalid profile: $PROFILE" >&2; exit 2 ;; esac

KICKOFF="Your home folder is agents/$NAME/. Read agents/$NAME/AGENT.md, agents/$NAME/TASKS.md, agents/$NAME/LESSONS.md, and SecondBrain/INDEX.md, then start the first active task."
TIER_ARGS=() PROMPT_ARGS=()
case "$HARNESS" in
  agy)
    [ "$TIER" = 2 ] && TIER_ARGS=(--effort medium)
    [ "$TIER" = 3 ] && TIER_ARGS=(--effort low)
    PROMPT_ARGS=(-i "$KICKOFF")
    ;;
  claude) # unverified: claude not installed locally
    [ "$TIER" = 2 ] && TIER_ARGS=(--model sonnet)
    [ "$TIER" = 3 ] && TIER_ARGS=(--model haiku)
    PROMPT_ARGS=("$KICKOFF")
    ;;
  codex) # unverified: codex not installed locally
    [ "$TIER" = 1 ] && TIER_ARGS=(--no-daemon)
    [ "$TIER" = 2 ] && TIER_ARGS=(--no-daemon -c 'model_reasoning_effort="medium"')
    [ "$TIER" = 3 ] && TIER_ARGS=(--no-daemon -c 'model_reasoning_effort="low"')
    PROMPT_ARGS=("$KICKOFF")
    ;;
  opencode) # verified: `opencode --help` has no --model flag at top-level
    PROMPT_ARGS=(--prompt "$KICKOFF")
    ;;
esac

PERM_ARGS=() ENFORCEMENT="none"
if [ -z "$RAW_CMD" ]; then
  if [ -x "$SCRIPT_DIR/perm-flags.sh" ]; then
    tmp_out="$(mktemp)" tmp_err="$(mktemp)"
    if "$SCRIPT_DIR/perm-flags.sh" "$HARNESS" "$PROFILE" "$WS" "$NAME" >"$tmp_out" 2>"$tmp_err"; then
      mapfile -t PERM_ARGS < "$tmp_out"
      ENFORCEMENT="$(sed -n 's/^ENFORCEMENT=//p' "$tmp_err" | head -n1)"
      ENFORCEMENT="${ENFORCEMENT:-none}"
    else
      echo "WARN: perm-flags.sh failed; launching without permission flags" >&2
    fi
    grep -E '^WARN:' "$tmp_err" >&2 || true
    rm -f "$tmp_out" "$tmp_err"
  else
    echo "WARN: perm-flags.sh missing; launching without permission flags" >&2
  fi
fi

CMD=()
if [ -n "$RAW_CMD" ]; then
  read -ra CMD <<<"$RAW_CMD"
else
  CMD=("$HARNESS")
  [ ${#TIER_ARGS[@]} -gt 0 ] && CMD+=("${TIER_ARGS[@]}")
  [ ${#PERM_ARGS[@]} -gt 0 ] && CMD+=("${PERM_ARGS[@]}")
  CMD+=("${PROMPT_ARGS[@]}")
fi

print_dry() { printf 'DRY:'; printf ' %q' "$@"; printf '\n'; }

if [ "$RUNTIME" = "outside" ]; then
  printf 'cd %q &&' "$WS"; printf ' %q' "${CMD[@]}"; printf '\n'
  exit 3
fi

CWD="$WS"
if [ "$USE_WORKTREE" -eq 1 ]; then
  if TOPLEVEL="$(git -C "$WS" rev-parse --show-toplevel 2>/dev/null)"; then
    WT_DIR="$HOME/.herdr/worktrees/$(basename "$TOPLEVEL")/$NAME"
    if [ ! -d "$WT_DIR" ]; then
      if [ "$DRY_RUN" -eq 1 ]; then
        print_dry git -C "$WS" worktree add "$WT_DIR" -b "agent/$NAME"
      else
        mkdir -p "$(dirname "$WT_DIR")"
        if git -C "$WS" show-ref --verify --quiet "refs/heads/agent/$NAME"; then
          git -C "$WS" worktree add "$WT_DIR" "agent/$NAME" >&2
        else
          git -C "$WS" worktree add "$WT_DIR" -b "agent/$NAME" >&2
        fi
      fi
    fi
    CWD="$WT_DIR"
    [ "$HARNESS" = "agy" ] && [ -z "$RAW_CMD" ] && CMD+=(--add-dir "$WS")
  else
    echo "WARN: --worktree requested but $WS is not a git repo; using $WS" >&2
  fi
fi

TID="dry"
launch_hc() {
  if [ "$DRY_RUN" -eq 1 ]; then print_dry "$@"; return 0; fi
  local out
  out="$("$@")" || exit 5
  TID="$(printf '%s' "$out" | jq -r '.address // .tid // .id // empty' 2>/dev/null || true)"
  [ -n "$TID" ] || TID="$(printf '%s\n' "$out" | sed -nE 's/^([a-z0-9]+) started.*/\1/p' | head -n1)"
  [ -n "$TID" ] || { echo "Failed to parse TID from: $out" >&2; exit 5; }
}

app_do() {
  if [ "$DRY_RUN" -eq 1 ]; then print_dry "$HERDR_APP" do "$@"; return 0; fi
  "$HERDR_APP" do "$@" >/dev/null 2>&1 || true
}

WATCHER=""
if [ "$ROLE" = "big-boss" ] || [ "$NAME" = "big-boss" ]; then
  LOCATION="big-boss-tab"
  launch_hc hc run --json --name "$NAME" --cwd "$CWD" --bg --keep --no-parent --outlive-parent --label "herdr.space=$SPACE_ID" -- "${CMD[@]}"
  app_do tab.rename --id "adopt:tb:$TID" --name "big-boss"
  if [ ! -f "$SCRIPT_DIR/crew-watch.sh" ]; then
    WATCHER="missing"
  elif hc get crew-watch --json >/dev/null 2>&1; then
    WATCHER="already-running"
  else
    CW_CMD=(hc run --name crew-watch --cwd "$WS" --bg --keep --outlive-parent --label "herdr.space=$SPACE_ID" -- bash "$SCRIPT_DIR/crew-watch.sh" --boss "$NAME" --workspace "$WS")
    if [ "$DRY_RUN" -eq 1 ]; then print_dry "${CW_CMD[@]}"; else "${CW_CMD[@]}" >/dev/null || true; fi
    WATCHER="started"
  fi
else
  PANES=0
  if [ -x "$HERDR_APP" ] && LS_JSON="$("$HERDR_APP" ls 2>/dev/null)"; then
    PANES="$(printf '%s' "$LS_JSON" | jq -r --arg sid "$SPACE_ID" '[.spaces[]?.tabs[]? | select(.id == ("workers-" + $sid)) | .terminals[]?] | length' 2>/dev/null || echo "")"
    [[ "$PANES" =~ ^[0-9]+$ ]] || { echo "WARN: pane count unknown" >&2; PANES=0; }
  else
    echo "WARN: pane count unknown" >&2
  fi
  if [ "$PANES" -lt 4 ]; then
    LOCATION="workers-tab"
    launch_hc hc run --json --name "$NAME" --cwd "$CWD" --bg --keep --outlive-parent --label "herdr.space=$SPACE_ID" --label "herdr.tab=workers-$SPACE_ID" -- "${CMD[@]}"
    app_do tab.rename --id "workers-$SPACE_ID" --name "workers"
    app_do pane.rename --pane "adopt:p:$TID" --name "$NAME"
  else
    LOCATION="headless"
    launch_hc hc run --json --name "$NAME" --cwd "$CWD" --bg --outlive-parent -- "${CMD[@]}"
  fi
fi

STATUS="dry-run"
if [ "$DRY_RUN" -eq 0 ]; then
  STATUS=""
  for _ in $(seq 1 15); do
    GET_JSON="$(hc get "$NAME" --json 2>/dev/null || true)"
    STATE="$(printf '%s' "$GET_JSON" | jq -r '.state // empty' 2>/dev/null || true)"
    S_STATE="$(printf '%s' "$GET_JSON" | jq -r '.status.state // empty' 2>/dev/null || true)"
    [ "$S_STATE" = "blocked" ] && { echo "Agent $NAME is blocked: $(printf '%s' "$GET_JSON" | jq -c '.status // .')" >&2; exit 4; }
    if [ "$STATE" = "live" ]; then
      case "$S_STATE" in working|idle|done) STATUS="$S_STATE"; break ;; esac
      [ -n "$RAW_CMD" ] && [ -z "$S_STATE" ] && { STATUS="live"; break; }
    fi
    sleep 2
  done
  [ -n "$STATUS" ] || { echo "Timed out waiting for $NAME to become live" >&2; exit 5; }
fi

jq -nc --arg name "$NAME" --arg tid "$TID" --arg location "$LOCATION" --arg harness "$HARNESS" \
  --argjson tier "$TIER" --arg profile "$PROFILE" --arg enforcement "$ENFORCEMENT" \
  --arg status "$STATUS" --arg cwd "$CWD" --arg watcher "$WATCHER" \
  'if $watcher == "" then {name:$name,tid:$tid,location:$location,harness:$harness,tier:$tier,profile:$profile,enforcement:$enforcement,status:$status,cwd:$cwd}
   else {name:$name,tid:$tid,location:$location,harness:$harness,tier:$tier,profile:$profile,enforcement:$enforcement,status:$status,cwd:$cwd,watcher:$watcher} end'
