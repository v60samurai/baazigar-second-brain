#!/bin/bash
# session-start-addon.sh — Baazigar Second Brain
# Loads CONTEXT.md snapshot from last session into Claude Code context.
# Sourced by session-start.sh (added by install.sh).

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
CONTEXT_KEY=$(echo "$PROJECT_DIR" | sed 's|/|-|g' | sed 's|^-||')
CONTEXT_FILE="$HOME/.claude/projects/${CONTEXT_KEY}/CONTEXT.md"

if [ -f "$CONTEXT_FILE" ]; then
  echo ""
  echo "# $CMEM baazigar-second-brain $(date '+%Y-%m-%d %I:%M%p %Z')"
  echo ""
  cat "$CONTEXT_FILE"
  echo ""
fi
