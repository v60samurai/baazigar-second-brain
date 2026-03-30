#!/bin/bash
# uninstall.sh — Baazigar Second Brain for Claude Code
# Removes all hooks and config. Optionally removes the vault.

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

info()    { printf "${BLUE}>${NC} %s\n" "$1"; }
success() { printf "${GREEN}+${NC} %s\n" "$1"; }
warn()    { printf "${YELLOW}!${NC} %s\n" "$1"; }

echo ""
printf "  ${BOLD}Uninstall Baazigar Second Brain${NC}\n"
echo "  ────────────────────────────────────────"
echo ""

HOOKS_DIR="$HOME/.claude/hooks"
ADDON_MARKER="# baazigar-second-brain"

# ─── 1. Remove hook files ─────────────────────────────────────────

info "Removing hook files..."

for hook in session-stop.sh user-prompt-submit.sh session-start-addon.sh; do
  if [ -f "$HOOKS_DIR/$hook" ]; then
    rm "$HOOKS_DIR/$hook"
    success "Removed $hook"
  else
    warn "$hook not found (already removed?)"
  fi
done

# ─── 2. Remove addon source line from session-start.sh ────────────

info "Cleaning session-start.sh..."

SESSION_START="$HOOKS_DIR/session-start.sh"

if [ -f "$SESSION_START" ]; then
  if grep -q "$ADDON_MARKER" "$SESSION_START" 2>/dev/null; then
    # Remove the marker line and the source line after it
    sed -i.bak "/$ADDON_MARKER/,+1d" "$SESSION_START"
    rm -f "$SESSION_START.bak"
    success "Removed addon source line from session-start.sh"
  else
    warn "No addon marker found in session-start.sh"
  fi

  # If session-start.sh is now empty (only shebang + comment), suggest removal
  LINES=$(grep -cv '^\s*$\|^\s*#' "$SESSION_START" 2>/dev/null || echo "0")
  if [ "$LINES" -eq 0 ]; then
    warn "session-start.sh is now empty. You can remove it: rm $SESSION_START"
  fi
else
  warn "session-start.sh not found"
fi

# ─── 3. Warn about settings.json ──────────────────────────────────

info "Checking settings.json..."

SETTINGS="$HOME/.claude/settings.json"

if [ -f "$SETTINGS" ]; then
  NEEDS_CLEANUP=false

  if grep -q '"Stop"' "$SETTINGS" 2>/dev/null; then
    NEEDS_CLEANUP=true
  fi
  if grep -q '"UserPromptSubmit"' "$SETTINGS" 2>/dev/null; then
    NEEDS_CLEANUP=true
  fi

  if [ "$NEEDS_CLEANUP" = true ]; then
    warn "Remove Stop and UserPromptSubmit entries from $SETTINGS"
    warn "See docs/manual-setup.md for the exact JSON to remove."
  else
    success "No second-brain hooks found in settings.json"
  fi
else
  success "No settings.json to clean"
fi

# ─── 4. Ask about vault ───────────────────────────────────────────

VAULT_DIR="$HOME/Second-Brain"

if [ -d "$VAULT_DIR" ]; then
  echo ""
  warn "~/Second-Brain vault still exists."
  warn "This contains your personal notes. Remove manually if desired:"
  warn "  rm -rf ~/Second-Brain"
fi

# ─── 5. Clean up CONTEXT.md files ─────────────────────────────────

CONTEXT_COUNT=$(find "$HOME/.claude/projects" -name "CONTEXT.md" 2>/dev/null | wc -l | tr -d ' ')
if [ "$CONTEXT_COUNT" -gt 0 ]; then
  warn "$CONTEXT_COUNT CONTEXT.md file(s) remain in ~/.claude/projects/"
  warn "These are harmless. Remove if desired:"
  warn "  find ~/.claude/projects -name CONTEXT.md -delete"
fi

# ─── Done ──────────────────────────────────────────────────────────

echo ""
echo "  ────────────────────────────────────────"
printf "  ${GREEN}${BOLD}Uninstall complete.${NC}\n"
echo ""
echo "  Restart Claude Code to apply changes."
echo ""
