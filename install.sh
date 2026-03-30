#!/bin/bash
# install.sh — Baazigar Second Brain for Claude Code
# Token-efficient cross-session memory system.
#
# What this does:
#   1. Copies hook scripts to ~/.claude/hooks/
#   2. Adds a source line to your session-start.sh (or creates one)
#   3. Patches settings.json with Stop + UserPromptSubmit hooks (or warns if exists)
#   4. Copies Obsidian vault template to ~/Second-Brain
#
# Prerequisites: macOS/Linux, Claude Code CLI, bash
#
# TO UNINSTALL: run ./uninstall.sh or see docs/manual-setup.md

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
error()   { printf "${RED}x${NC} %s\n" "$1"; exit 1; }

echo ""
printf "  ${BOLD}Baazigar Second Brain for Claude Code${NC}\n"
echo "  ────────────────────────────────────────"
echo ""

# Prerequisites
command -v claude >/dev/null 2>&1 || error "Claude Code CLI not found. Install from https://claude.ai/code"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOKS_DIR="$HOME/.claude/hooks"
SETTINGS="$HOME/.claude/settings.json"
VAULT_DIR="$HOME/Second-Brain"
ADDON_MARKER="# baazigar-second-brain"

# ─── 1. Deploy hooks ──────────────────────────────────────────────

info "Deploying hooks..."
mkdir -p "$HOOKS_DIR"

cp "$REPO_DIR/hooks/session-stop.sh" "$HOOKS_DIR/session-stop.sh"
chmod +x "$HOOKS_DIR/session-stop.sh"
success "session-stop.sh deployed"

cp "$REPO_DIR/hooks/user-prompt-submit.sh" "$HOOKS_DIR/user-prompt-submit.sh"
chmod +x "$HOOKS_DIR/user-prompt-submit.sh"
success "user-prompt-submit.sh deployed"

cp "$REPO_DIR/hooks/session-start-addon.sh" "$HOOKS_DIR/session-start-addon.sh"
chmod +x "$HOOKS_DIR/session-start-addon.sh"
success "session-start-addon.sh deployed"

# ─── 2. Wire session-start addon ──────────────────────────────────

info "Wiring session-start addon..."

SESSION_START="$HOOKS_DIR/session-start.sh"

if [ -f "$SESSION_START" ]; then
  if grep -q "$ADDON_MARKER" "$SESSION_START" 2>/dev/null; then
    success "session-start.sh already has addon source line"
  else
    printf '\n%s\n%s\n' "$ADDON_MARKER" '[ -f ~/.claude/hooks/session-start-addon.sh ] && source ~/.claude/hooks/session-start-addon.sh' >> "$SESSION_START"
    success "Added addon source line to existing session-start.sh"
  fi
else
  cat > "$SESSION_START" << 'STARTEOF'
#!/bin/bash
# session-start.sh — Created by Baazigar Second Brain installer

# baazigar-second-brain
[ -f ~/.claude/hooks/session-start-addon.sh ] && source ~/.claude/hooks/session-start-addon.sh
STARTEOF
  chmod +x "$SESSION_START"
  success "Created session-start.sh with addon"
fi

# ─── 3. Patch settings.json ───────────────────────────────────────

info "Checking settings.json..."

NEEDS_MANUAL=false

if [ ! -f "$SETTINGS" ]; then
  cp "$REPO_DIR/claude-config/settings-hooks-only.json" "$SETTINGS"
  success "Created settings.json with all hooks wired"
else
  # Check if Stop hook already exists
  if grep -q '"Stop"' "$SETTINGS" 2>/dev/null; then
    success "Stop hook already present in settings.json"
  else
    NEEDS_MANUAL=true
  fi

  if grep -q '"UserPromptSubmit"' "$SETTINGS" 2>/dev/null; then
    success "UserPromptSubmit hook already present in settings.json"
  else
    NEEDS_MANUAL=true
  fi

  if [ "$NEEDS_MANUAL" = true ]; then
    warn "settings.json exists but is missing hook entries."
    warn "Add Stop and UserPromptSubmit hooks manually."
    warn "See: docs/manual-setup.md"
  fi
fi

# ─── 4. Set up vault ──────────────────────────────────────────────

info "Setting up Obsidian vault template..."

if [ -d "$VAULT_DIR" ]; then
  warn "~/Second-Brain already exists. Skipping vault creation."
else
  cp -r "$REPO_DIR/vault-template" "$VAULT_DIR"
  success "Vault created at ~/Second-Brain"
fi

# ─── Done ──────────────────────────────────────────────────────────

echo ""
echo "  ────────────────────────────────────────"
printf "  ${GREEN}${BOLD}Setup complete!${NC}\n"
echo ""
echo "  Next steps:"
echo "  1. Restart Claude Code to load the new hooks"
echo "  2. Install Obsidian (https://obsidian.md) and open ~/Second-Brain as vault"
echo "  3. Install 'Claude Code MCP' Obsidian plugin (by iansinnott)"
echo "  4. Enable AutoDream: in Claude Code, run /memory and toggle AutoDream ON"
echo "  5. Add your existing notes to ~/Second-Brain/"
echo ""

if [ "$NEEDS_MANUAL" = true ]; then
  printf "  ${YELLOW}!${NC} You need to manually add hooks to settings.json.\n"
  echo "  See: docs/manual-setup.md"
  echo ""
fi

echo "  Enhanced summaries (optional): export SECOND_BRAIN_ENHANCE=1"
echo "  Token savings: ~90%% reduction in session-start overhead"
echo ""
