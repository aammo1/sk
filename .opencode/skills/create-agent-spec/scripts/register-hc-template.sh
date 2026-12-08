#!/usr/bin/env bash
set -euo pipefail

# Register or update an hc template for a workspace agent (idempotent).
# Usage: register-hc-template.sh <workspace-root> <agent-name> [--harness agy|claude|codex|opencode]

usage() {
  echo "Usage: $(basename "$0") <workspace-root> <agent-name> [--harness agy|claude|codex|opencode]" >&2
  exit 2
}

if [ "$#" -lt 2 ]; then
  usage
fi

WORKSPACE_ROOT="$1"
AGENT_NAME="$2"
shift 2

HARNESS=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --harness)
      [ "$#" -ge 2 ] || usage
      HARNESS="$2"
      shift 2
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
    detected="$(hc get "$HC_TERMINAL_ID" --json 2>/dev/null | sed -n 's/.*"name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1 || true)"
    case "$detected" in
      agy|claude|codex|opencode) HARNESS="$detected" ;;
    esac
  fi
  HARNESS="${HARNESS:-agy}"
fi

# Tier rules matching launch-agent.sh:
#   Tier 1: big-boss
#   Tier 2: builder, qa-reviewer, analyst, researcher, opportunity-finder, marketer, custom (and unknown slugs)
#   Tier 3: ads-creator, copywriter, order-ops, support-agent, video-producer, chief-of-staff
case "$AGENT_NAME" in
  big-boss)
    TIER=1
    ;;
  ads-creator|copywriter|order-ops|support-agent|video-producer|chief-of-staff)
    TIER=3
    ;;
  *)
    TIER=2
    ;;
esac

case "$HARNESS" in
  agy)
    case "$TIER" in
      1) COMMAND="agy" ;;
      2) COMMAND="agy --effort medium" ;;
      3) COMMAND="agy --effort low" ;;
    esac
    ;;
  claude)
    case "$TIER" in
      1) COMMAND="claude" ;;
      2) COMMAND="claude --model sonnet" ;;
      3) COMMAND="claude --model haiku" ;;
    esac
    ;;
  codex)
    case "$TIER" in
      1) COMMAND="codex --no-daemon" ;;
      2) COMMAND='codex --no-daemon -c model_reasoning_effort="medium"' ;;
      3) COMMAND='codex --no-daemon -c model_reasoning_effort="low"' ;;
    esac
    ;;
  opencode)
    COMMAND="opencode"
    ;;
  *)
    echo "Unsupported harness '$HARNESS' (expected agy, claude, codex, or opencode)" >&2
    exit 1
    ;;
esac

# Extract role tagline from AGENT.md if available.
DESCRIPTION="$(sed -n 's/^\*\*Role:\*\*[[:space:]]*//p' "$AGENT_MD" | head -n1 | tr -d '\r')"
if [ -z "$DESCRIPTION" ]; then
  DESCRIPTION="Workspace agent $AGENT_NAME"
fi
DESCRIPTION="${DESCRIPTION//\"/\\\"}"

TEMPLATE_DIR="${HOME}/.config/herdr-core/templates"
TEMPLATE_PATH="${TEMPLATE_DIR}/${AGENT_NAME}.md"

mkdir -p "$TEMPLATE_DIR"

if [ -f "$TEMPLATE_PATH" ] && ! grep -q 'created-by=create-agent-spec' "$TEMPLATE_PATH"; then
  echo "Refusing to overwrite existing template not created by create-agent-spec: $TEMPLATE_PATH" >&2
  exit 1
fi

cat > "$TEMPLATE_PATH" <<EOF
---
name: ${AGENT_NAME}
description: "${DESCRIPTION}"
command: ${COMMAND}
---
<!-- created-by=create-agent-spec -->
Your home folder is agents/${AGENT_NAME}/. Read agents/${AGENT_NAME}/AGENT.md, agents/${AGENT_NAME}/TASKS.md, agents/${AGENT_NAME}/LESSONS.md, and SecondBrain/INDEX.md, then complete the task below:
EOF

echo "$TEMPLATE_PATH"
