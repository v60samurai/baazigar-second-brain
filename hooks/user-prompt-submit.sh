#!/bin/bash
# user-prompt-submit.sh — Baazigar Second Brain
# Fires on UserPromptSubmit event. Warns when messages are too vague.
# Non-blocking: prints warning to stderr, never prevents submission.

# Read user prompt from stdin (Claude Code pipes it)
USER_PROMPT=""
if [ -n "${CLAUDE_USER_PROMPT:-}" ]; then
  USER_PROMPT="$CLAUDE_USER_PROMPT"
elif ! [ -t 0 ]; then
  USER_PROMPT=$(cat)
fi

# Skip if empty or slash command
if [ -z "$USER_PROMPT" ] || [[ "$USER_PROMPT" == /* ]]; then
  exit 0
fi

WORD_COUNT=$(printf '%s' "$USER_PROMPT" | wc -w | tr -d ' ')

if [ "$WORD_COUNT" -lt 5 ]; then
  SNIPPET=$(printf '%s' "$USER_PROMPT" | head -c 30)
  echo "second-brain: short message (${WORD_COUNT} words). Vague messages burn 100K+ tokens in tool loops." >&2
  echo "  Instead of '${SNIPPET}' try: 'Yes, update [file] and run [test]'" >&2
fi

exit 0
