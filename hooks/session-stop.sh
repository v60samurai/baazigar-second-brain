#!/bin/bash
# session-stop.sh — Baazigar Second Brain
# Fires on Claude Code Stop event. Writes a lightweight CONTEXT.md snapshot.
#
# Default: uses CLAUDE_SESSION_SUMMARY env var (zero API cost).
# Opt-in: set SECOND_BRAIN_ENHANCE=1 to use Haiku for richer summaries (requires API key).

set -euo pipefail

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
PROJECT_NAME=$(basename "$PROJECT_DIR" | tr -cd '[:alnum:] _-')
CONTEXT_KEY=$(echo "$PROJECT_DIR" | sed 's|/|-|g' | sed 's|^-||')
CONTEXT_FILE="$HOME/.claude/projects/${CONTEXT_KEY}/CONTEXT.md"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M')

mkdir -p "$(dirname "$CONTEXT_FILE")"

write_stub() {
  cat > "$CONTEXT_FILE" << EOF
# Context: ${PROJECT_NAME}
Updated: ${TIMESTAMP}

## Last session
Stopped at: ${TIMESTAMP}
Auto-summary unavailable. Review recent git log for context.

## Next
Continue from where you left off. Check git log --oneline -5 for recent changes.
EOF
  echo "second-brain: stub written (no summary available)" >&2
}

write_from_summary() {
  local summary="$1"
  cat > "$CONTEXT_FILE" << EOF
# Context: ${PROJECT_NAME}
Updated: ${TIMESTAMP}

## Last session
${summary}

## Next
Continue from where you left off.
EOF
  echo "second-brain: context snapshot written to $CONTEXT_FILE" >&2
}

write_enhanced() {
  local summary="$1"
  local claude_bin
  claude_bin=$(command -v claude 2>/dev/null || echo "")

  if [ -z "$claude_bin" ]; then
    write_from_summary "$summary"
    return
  fi

  local prompt="You are writing a CONTEXT.md file for the next Claude Code session.
Project: ${PROJECT_NAME}
Write a summary in exactly this format (under 150 words total):

# Context: ${PROJECT_NAME}
Updated: ${TIMESTAMP}

## What we're building
[1 sentence]

## Last session
- Built: [what was completed]
- Decision: [key choice made, or 'none']
- Stopped at: [exact task/file/state]

## Next
[1-2 sentences]

Session summary to use:"

  printf '%s\n---\n%s' "$prompt" "$summary" \
    | "$claude_bin" -p --model claude-haiku-4-5-20251001 --max-tokens 300 \
    > "$CONTEXT_FILE" 2>/dev/null \
    || write_from_summary "$summary"

  echo "second-brain: enhanced context written to $CONTEXT_FILE" >&2
}

# Read session summary from stdin (Claude Code pipes it on Stop)
SESSION_SUMMARY=""
if [ -n "${CLAUDE_SESSION_SUMMARY:-}" ]; then
  SESSION_SUMMARY="$CLAUDE_SESSION_SUMMARY"
elif ! [ -t 0 ]; then
  SESSION_SUMMARY=$(cat)
fi

# No summary? Write stub and exit
if [ -z "$SESSION_SUMMARY" ]; then
  write_stub
  exit 0
fi

# Enhanced mode (opt-in): use Haiku for structured summary
if [ "${SECOND_BRAIN_ENHANCE:-0}" = "1" ]; then
  write_enhanced "$SESSION_SUMMARY"
else
  write_from_summary "$SESSION_SUMMARY"
fi

# Long session reminder
TOOL_CALL_COUNT="${CLAUDE_TOOL_CALL_COUNT:-0}"
if [ "$TOOL_CALL_COUNT" -gt 20 ] 2>/dev/null; then
  printf '\n> Long session (%s tool calls). Consider /clear at start of next session.\n' "$TOOL_CALL_COUNT" >> "$CONTEXT_FILE"
fi
