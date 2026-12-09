#!/usr/bin/env bash
set -euo pipefail

H="${1:?harness}"
P="${2:?profile}"
WS="${3:?workspace}"
N="${4:?name}"

# Normalize trailing slash on workspace root (preserve "/" if root)
if [[ "$WS" != "/" ]]; then
  WS="${WS%/}"
fi

emit() { printf '%s\n' "$@"; }
enf() { echo "ENFORCEMENT=$1" >&2; }

case "$P" in
  boss|writer|ops|analyst|builder) ;;
  *)
    echo "WARN: unknown profile $P" >&2
    exit 2
    ;;
esac

case "$H" in
  agy)
    raw_dir="${WS}/SecondBrain/raw/"
    raw_rel="SecondBrain/raw/"
    case "$P" in
      boss)
        settings=$(jq -cn --arg raw "$raw_dir" --arg rel "$raw_rel" \
          '{permissions:{deny:[("write_file(" + $raw + ")"),("write_file(" + $rel + ")")]}}')
        emit --settings "$settings"
        enf partial
        ;;
      writer)
        settings=$(jq -cn --arg raw "$raw_dir" --arg rel "$raw_rel" \
          '{permissions:{deny:[("write_file(" + $raw + ")"),("write_file(" + $rel + ")"),"command(*)"]}}')
        emit --sandbox --settings "$settings"
        enf partial
        ;;
      ops)
        settings=$(jq -cn --arg raw "$raw_dir" --arg rel "$raw_rel" \
          '{permissions:{deny:[("write_file(" + $raw + ")"),("write_file(" + $rel + ")"),"command(*)","read_url(*)","execute_url(*)","download_url(*)"]}}')
        emit --sandbox --settings "$settings"
        enf partial
        ;;
      analyst|builder)
        settings=$(jq -cn --arg raw "$raw_dir" --arg rel "$raw_rel" \
          '{permissions:{deny:[("write_file(" + $raw + ")"),("write_file(" + $rel + ")"),"read_url(*)","execute_url(*)","download_url(*)"]}}')
        if [[ "$P" == "analyst" ]]; then
          emit --sandbox --settings "$settings"
        else
          emit --settings "$settings"
        fi
        enf partial
        ;;
    esac
    ;;
  claude) # unverified
    settings='{"permissions":{"deny":["Edit(SecondBrain/raw/**)","Write(SecondBrain/raw/**)"]}}'
    case "$P" in
      boss)
        emit --settings "$settings"
        enf partial
        ;;
      writer)
        emit --disallowedTools "Bash" --settings "$settings"
        enf partial
        ;;
      ops)
        emit --disallowedTools "Bash,WebFetch,WebSearch" --settings "$settings"
        enf partial
        ;;
      analyst|builder)
        emit --disallowedTools "WebFetch,WebSearch" --settings "$settings"
        enf partial
        ;;
    esac
    ;;
  codex) # unverified
    case "$P" in
      boss)
        emit --ask-for-approval "on-request"
        enf none
        ;;
      writer|ops|analyst|builder)
        emit --sandbox "workspace-write" --ask-for-approval "on-request"
        enf partial
        ;;
    esac
    ;;
  opencode)
    echo "WARN: opencode permissions need env OPENCODE_CONFIG_CONTENT=..." >&2
    enf none
    ;;
  pi) # verified via `pi --help` on this host (no path-scoped write deny CLI flag)
    case "$P" in
      boss)
        enf none
        ;;
      writer)
        emit --tools "+grep,+find,+ls" --exclude-tools "bash,powershell"
        enf partial
        ;;
      ops)
        emit --no-mcp --tools "+grep,+find,+ls" --exclude-tools "bash,powershell"
        enf partial
        ;;
      analyst|builder)
        emit --no-mcp
        enf partial
        ;;
    esac
    ;;
  *)
    echo "WARN: unknown harness $H" >&2
    exit 2
    ;;
esac
