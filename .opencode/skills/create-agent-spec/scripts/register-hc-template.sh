#!/usr/bin/env bash
set -euo pipefail

# Register or update an hc template for a workspace agent (idempotent).
# Namespaces templates as <workspace-slug>-<agent-name> by default to avoid
# collisions across workspaces (use --global for an un-namespaced name).
# Usage: register-hc-template.sh <workspace-root> <agent-name> [--harness agy|claude|codex|opencode|pi] [--global]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "Usage: $(basename "$0") <workspace-root> <agent-name> [--harness agy|claude|codex|opencode|pi] [--global]" >&2
  exit 2
}

if [ "$#" -lt 2 ]; then
  usage
fi

WORKSPACE_ROOT="$1"
AGENT_NAME="$2"
shift 2

HARNESS=""
GLOBAL=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --harness)
      [ "$#" -ge 2 ] || usage
      HARNESS="$2"
      shift 2
      ;;
    --global)
      GLOBAL=1
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      ;;
  esac
done

if [[ ! "$AGENT_NAME" =~ ^[a-z][a-z0-9_-]{0,31}$ ]]; then
  echo "Invalid agent name '$AGENT_NAME' (must match ^[a-z][a-z0-9_-]{0,31}$)" >&2
  exit 1
fi

if [ ! -d "$WORKSPACE_ROOT" ]; then
  echo "Workspace root does not exist: $WORKSPACE_ROOT" >&2
  exit 1
fi

WORKSPACE_ROOT="$(cd "$WORKSPACE_ROOT" && pwd)"
AGENT_MD="$WORKSPACE_ROOT/agents/$AGENT_NAME/AGENT.md"
if [ ! -f "$AGENT_MD" ]; then
  echo "Agent spec not found: $AGENT_MD" >&2
  exit 1
fi

# Auto-detect caller harness from hc if inside a Herdr Desktop terminal; default to agy.
if [ -z "$HARNESS" ]; then
  if [ -n "${HC_TERMINAL_ID:-}" ] && command -v hc >/dev/null 2>&1; then
    detected="$(hc get "$HC_TERMINAL_ID" --json 2>/dev/null | jq -r '.foreground.name // empty' 2>/dev/null || true)"
    case "$detected" in
      agy|claude|codex|opencode|pi) HARNESS="$detected" ;;
    esac
  fi
  HARNESS="${HARNESS:-agy}"
fi

# Tier & Profile rules matching launch-agent.sh (AGENT.md wins over name-based map).
TIER="$(sed -nE 's/^\*\*Tier:\*\*[[:space:]]*`?([123])`?.*/\1/p' "$AGENT_MD" | head -n1)"
if [ -z "$TIER" ]; then
  case "$AGENT_NAME" in
    big-boss) TIER=1 ;;
    ads-creator|copywriter|order-ops|support-agent|video-producer|chief-of-staff) TIER=3 ;;
    *) TIER=2 ;;
  esac
fi

PROFILE="$(sed -nE 's/^\*\*Profile:\*\*[[:space:]]*`?([a-z0-9]+)`?.*/\1/p' "$AGENT_MD" | head -n1)"
if [ -z "$PROFILE" ]; then
  case "$AGENT_NAME" in
    big-boss) PROFILE="boss" ;;
    builder) PROFILE="builder" ;;
    analyst|qa-reviewer) PROFILE="analyst" ;;
    order-ops|support-agent|chief-of-staff) PROFILE="ops" ;;
    *) PROFILE="writer" ;;
  esac
fi

CMD_PARTS=()
case "$HARNESS" in
  agy)
    CMD_PARTS=(agy)
    [ "$TIER" = 2 ] && CMD_PARTS+=(--effort medium)
    [ "$TIER" = 3 ] && CMD_PARTS+=(--effort low)
    ;;
  claude)
    CMD_PARTS=(claude)
    [ "$TIER" = 2 ] && CMD_PARTS+=(--model sonnet)
    [ "$TIER" = 3 ] && CMD_PARTS+=(--model haiku)
    ;;
  codex)
    CMD_PARTS=(codex --no-daemon)
    [ "$TIER" = 2 ] && CMD_PARTS+=(-c 'model_reasoning_effort="medium"')
    [ "$TIER" = 3 ] && CMD_PARTS+=(-c 'model_reasoning_effort="low"')
    ;;
  opencode)
    CMD_PARTS=(opencode)
    ;;
  pi)
    CMD_PARTS=(pi --name "$AGENT_NAME")
    [ "$TIER" = 1 ] && CMD_PARTS+=(--thinking high)
    [ "$TIER" = 2 ] && CMD_PARTS+=(--thinking medium)
    [ "$TIER" = 3 ] && CMD_PARTS+=(--thinking low)
    ;;
  *)
    echo "Unsupported harness '$HARNESS' (expected agy, claude, codex, opencode, or pi)" >&2
    exit 1
    ;;
esac

# Append harness permission flags from perm-flags.sh so templates keep the same boundaries.
if [ -x "$SCRIPT_DIR/perm-flags.sh" ]; then
  tmp_out="$(mktemp)" tmp_err="$(mktemp)"
  if "$SCRIPT_DIR/perm-flags.sh" "$HARNESS" "$PROFILE" "$WORKSPACE_ROOT" "$AGENT_NAME" >"$tmp_out" 2>"$tmp_err"; then
    mapfile -t PERM_ARGS < "$tmp_out"
    [ ${#PERM_ARGS[@]} -gt 0 ] && CMD_PARTS+=("${PERM_ARGS[@]}")
  else
    echo "WARN: perm-flags.sh failed; registering template without permission flags" >&2
  fi
  grep -E '^WARN:' "$tmp_err" >&2 || true
  rm -f "$tmp_out" "$tmp_err"
fi

# Format argv cleanly for hc's literal command line (single-quote args with spaces/metachars).
shell_join() {
  local out="" arg escaped
  for arg in "$@"; do
    if [[ "$arg" =~ ^[A-Za-z0-9_./:@=+-]+$ ]]; then
      escaped="$arg"
    else
      escaped="'${arg//\'/\'\\\'\'}'"
    fi
    if [ -z "$out" ]; then out="$escaped"; else out="$out $escaped"; fi
  done
  printf '%s' "$out"
}
COMMAND="$(shell_join "${CMD_PARTS[@]}")"

# Extract role tagline from AGENT.md if available (hc parses frontmatter values literally, no outer quotes).
DESCRIPTION="$(sed -n 's/^\*\*Role:\*\*[[:space:]]*//p' "$AGENT_MD" | head -n1 | tr -d '\r\n')"
if [ -z "$DESCRIPTION" ]; then
  DESCRIPTION="Workspace agent $AGENT_NAME"
fi

if [ "$GLOBAL" -eq 1 ]; then
  TEMPLATE_NAME="$AGENT_NAME"
else
  WS_SLUG="$(basename "$WORKSPACE_ROOT" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9_-]+/-/g; s/^-+//; s/-+$//')"
  WS_SLUG="${WS_SLUG:-ws}"
  TEMPLATE_NAME="${WS_SLUG}-${AGENT_NAME}"
fi

TEMPLATE_DIR="${HOME}/.config/herdr-core/templates"
TEMPLATE_PATH="${TEMPLATE_DIR}/${TEMPLATE_NAME}.md"

mkdir -p "$TEMPLATE_DIR"

if [ -f "$TEMPLATE_PATH" ] && ! grep -q 'created-by=create-agent-spec' "$TEMPLATE_PATH"; then
  echo "Refusing to overwrite existing template not created by create-agent-spec: $TEMPLATE_PATH" >&2
  exit 1
fi

cat > "$TEMPLATE_PATH" <<EOF
---
name: ${TEMPLATE_NAME}
description: ${DESCRIPTION}
command: ${COMMAND}
---
<!-- created-by=create-agent-spec -->
Your home folder is agents/${AGENT_NAME}/. Read agents/${AGENT_NAME}/AGENT.md, agents/${AGENT_NAME}/TASKS.md, agents/${AGENT_NAME}/LESSONS.md, and SecondBrain/INDEX.md, then complete the task below:
EOF

echo "$TEMPLATE_PATH"
