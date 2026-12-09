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
USE_WORKTREE=0 DRY_RUN=0 NEW_TAB=0

usage() {
  echo "Usage: launch-agent.sh --name <agent> --workspace <root> [--role <role>] [--harness agy|claude|codex|opencode|pi] [--tier 1|2|3] [--profile boss|writer|ops|analyst|builder] [--new-tab] [--worktree] [--cmd \"<cmd>\"] [--dry-run]" >&2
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
    --new-tab) NEW_TAB=1; shift ;;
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

if PLACEHOLDERS="$(grep -rn --exclude-dir=skills "{{" "$AGENT_DIR" 2>/dev/null)"; then
  echo "unresolved placeholders:" >&2
  echo "$PLACEHOLDERS" >&2
  exit 2
fi

ROLE="${ROLE:-$NAME}"

# Profile/Tier: CLI flag > AGENT.md (**Profile:** / **Tier:**) > preset role map.
md_field() { sed -nE "s/^\*\*$1:\*\*[[:space:]]*\`?([a-z0-9]+)\`?.*/\1/p" "$AGENT_DIR/AGENT.md" | head -n1; }
[ -n "$PROFILE" ] || PROFILE="$(md_field Profile)"
[ -n "$TIER" ] || TIER="$(md_field Tier)"
case "$ROLE" in
  big-boss|ads-creator|copywriter|marketer|opportunity-finder|order-ops|support-agent|researcher|analyst|builder|qa-reviewer|video-producer|chief-of-staff) ;;
  *) [ -n "$PROFILE" ] && [ -n "$TIER" ] || { echo "Custom role '$ROLE' needs --profile and --tier (or **Profile:**/**Tier:** lines in AGENT.md)" >&2; exit 2; } ;;
esac
if [ -n "${HC_TERMINAL_SOCKET:-}" ] && command -v hc >/dev/null 2>&1; then RUNTIME="desktop"
elif [ "${HERDR_ENV:-}" = "1" ] && command -v herdr >/dev/null 2>&1; then RUNTIME="tui"
else RUNTIME="outside"; fi

[ "$RUNTIME" = "tui" ] && { echo "Herdr TUI detected: follow references/herdr-tui.md" >&2; exit 6; }

SPACE_ID="" CALLER_HARNESS="" CALLER_TAB_ID="" CALLER_PANE_ID=""
if [ "$RUNTIME" = "desktop" ] && [ -n "${HC_TERMINAL_ID:-}" ]; then
  CALLER_JSON="$(hc get "$HC_TERMINAL_ID" --json 2>/dev/null || true)"
  if [ -n "$CALLER_JSON" ]; then
    SPACE_ID="$(printf '%s' "$CALLER_JSON" | jq -r '.labels["herdr.space"] // empty' 2>/dev/null || true)"
    CALLER_TAB_ID="$(printf '%s' "$CALLER_JSON" | jq -r '.labels["herdr.tab"] // empty' 2>/dev/null || true)"
    CALLER_HARNESS="$(printf '%s' "$CALLER_JSON" | jq -r '.foreground.name // empty' 2>/dev/null || true)"
  fi
  if [ -x "$HERDR_APP" ] && CALLER_LS="$("$HERDR_APP" ls 2>/dev/null)"; then
    CALLER_PANE_ID="$(printf '%s' "$CALLER_LS" | jq -r --arg tid "$HC_TERMINAL_ID" '.spaces[]?.tabs[]?.terminals[]? | select(.terminal == $tid) | .pane // empty' 2>/dev/null | head -n1 || true)"
    [ -n "$CALLER_TAB_ID" ] || CALLER_TAB_ID="$(printf '%s' "$CALLER_LS" | jq -r --arg tid "$HC_TERMINAL_ID" '.spaces[]?.tabs[]? | select(.terminals[]?.terminal == $tid) | .id // empty' 2>/dev/null | head -n1 || true)"
  fi
fi

if [ -z "$HARNESS" ]; then
  case "$CALLER_HARNESS" in agy|claude|codex|opencode|pi) HARNESS="$CALLER_HARNESS" ;; *) HARNESS="agy" ;; esac
fi
case "$HARNESS" in agy|claude|codex|opencode|pi) ;; *) echo "Unsupported harness: $HARNESS" >&2; exit 2 ;; esac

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
  pi) # verified via `pi --help` on this host
    [ "$TIER" = 1 ] && TIER_ARGS=(--name "$NAME" --thinking high)
    [ "$TIER" = 2 ] && TIER_ARGS=(--name "$NAME" --thinking medium)
    [ "$TIER" = 3 ] && TIER_ARGS=(--name "$NAME" --thinking low)
    PROMPT_ARGS=(-- "$KICKOFF")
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

# A terminal is "alive" if live and its foreground is not a bare shell (dead harness left by --keep/restart).
term_alive() {
  hc get "$1" --json 2>/dev/null | jq -e '(.state == "live") and ((.foreground.argv // []) as $a | ($a | length) != 1 or (($a[0] // "") | test("(^|/)(ba|z|fi|da)?sh$") | not))' >/dev/null 2>&1
}
# Free a name held by a dead/finished terminal so it can be relaunched.
free_name() {
  hc get "$1" --json >/dev/null 2>&1 || return 0
  echo "WARN: replacing dead terminal '$1'" >&2
  if [ "$DRY_RUN" -eq 1 ]; then print_dry hc kill "$1"; print_dry hc rm "$1"; return 0; fi
  hc kill "$1" >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5; do hc rm "$1" >/dev/null 2>&1 && return 0; sleep 1; done
  echo "Could not free terminal name '$1'" >&2; exit 5
}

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

start_crew_watch() {
  local boss_target="$1"
  if [ ! -f "$SCRIPT_DIR/crew-watch.sh" ]; then
    WATCHER="missing"
    return 0
  fi
  if term_alive crew-watch; then
    # Reuse crew-watch only if it is already watching this exact boss and workspace.
    if hc get crew-watch --json 2>/dev/null | jq -e --arg b "$boss_target" --arg w "$WS" \
      '(.foreground.argv // []) | (index($b) != null) and (index($w) != null)' >/dev/null 2>&1; then
      WATCHER="already-running"
      return 0
    fi
    echo "WARN: restarting crew-watch for boss '$boss_target' in '$WS'" >&2
    if [ "$DRY_RUN" -eq 1 ]; then
      print_dry hc kill crew-watch
      print_dry hc rm crew-watch
    else
      hc kill crew-watch >/dev/null 2>&1 || true
      for _ in 1 2 3 4 5; do hc rm crew-watch >/dev/null 2>&1 && break; sleep 1; done
    fi
  else
    free_name crew-watch
  fi
  CW_CMD=(hc run --name crew-watch --cwd "$WS" --bg --keep --outlive-parent --label "herdr.space=$SPACE_ID" -- bash "$SCRIPT_DIR/crew-watch.sh" --boss "$boss_target" --workspace "$WS")
  if [ "$DRY_RUN" -eq 1 ]; then print_dry "${CW_CMD[@]}"; else "${CW_CMD[@]}" >/dev/null || true; fi
  WATCHER="started"
}

IS_BOSS=0
if [ "$ROLE" = "big-boss" ] || [ "$NAME" = "big-boss" ]; then IS_BOSS=1; fi

# Default for big-boss inside Herdr Desktop: adopt the current window/tab in-place (pass --new-tab to spawn a separate tab).
IN_PLACE=0
if [ "$IS_BOSS" -eq 1 ] && [ "$NEW_TAB" -eq 0 ] && [ -n "${HC_TERMINAL_ID:-}" ] && [ -z "$RAW_CMD" ] && [ "$USE_WORKTREE" -eq 0 ]; then
  IN_PLACE=1
fi

if [ "$IN_PLACE" -eq 1 ]; then
  EXISTING_ADDR="$(hc get "$NAME" --json 2>/dev/null | jq -r '.address // empty' 2>/dev/null || true)"
  if [ -n "$EXISTING_ADDR" ] && [ "$EXISTING_ADDR" != "$HC_TERMINAL_ID" ] && term_alive "$NAME"; then
    echo "Agent $NAME is already running in another terminal ($EXISTING_ADDR); send it RELOAD: instead" >&2
    exit 7
  fi
else
  if term_alive "$NAME"; then echo "Agent $NAME is already running (send it RELOAD: instead)" >&2; exit 7; fi
  free_name "$NAME"
fi

WATCHER=""
if [ "$IN_PLACE" -eq 1 ]; then
  LOCATION="current-tab"
  TID="$HC_TERMINAL_ID"
  ENFORCEMENT="none"
  if [ "$DRY_RUN" -eq 1 ]; then
    print_dry hc label "$HC_TERMINAL_ID" "herdr.agent=$NAME"
  else
    hc label "$HC_TERMINAL_ID" "herdr.agent=$NAME" >/dev/null 2>&1 || true
  fi
  [ -n "$CALLER_TAB_ID" ] && app_do tab.rename --id "$CALLER_TAB_ID" --name "big-boss"
  [ -n "$CALLER_PANE_ID" ] && app_do pane.rename --pane "$CALLER_PANE_ID" --name "big-boss"
  start_crew_watch "$HC_TERMINAL_ID"
elif [ "$IS_BOSS" -eq 1 ]; then
  LOCATION="big-boss-tab"
  launch_hc hc run --json --name "$NAME" --cwd "$CWD" --bg --keep --no-parent --outlive-parent --label "herdr.space=$SPACE_ID" -- "${CMD[@]}"
  app_do tab.rename --id "adopt:tb:$TID" --name "big-boss"
  start_crew_watch "$NAME"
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
if [ "$IN_PLACE" -eq 1 ]; then
  [ "$DRY_RUN" -eq 0 ] && STATUS="in-place"
elif [ "$DRY_RUN" -eq 0 ]; then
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
