#!/bin/bash
# install.sh — Baazigar Second Brain for Claude Code
# One-command installer. Handles settings.json merge automatically.
# Usage: curl -fsSL https://raw.githubusercontent.com/v60samurai/baazigar-second-brain/main/install.sh | bash

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

info()     { printf "${BLUE}>${NC} %s\n" "$1"; }
success()  { printf "${GREEN}✓${NC} %s\n" "$1"; }
warn()     { printf "${YELLOW}!${NC} %s\n" "$1"; }
error()    { printf "${RED}✗${NC} %s\n" "$1"; exit 1; }

# Checklist state — populated during install, printed at end
CHECKLIST=()
add_ok()   { CHECKLIST+=("  ${GREEN}✅${NC} $1"); }
add_warn() { CHECKLIST+=("  ${YELLOW}⚠️${NC}  $1"); }

echo ""
printf "  ${BOLD}Baazigar Second Brain for Claude Code${NC}\n"
echo "  ────────────────────────────────────────"
echo ""

# ─── Phase 2: Pre-flight checks ───────────────────────────────────

info "Checking prerequisites..."

if ! command -v claude >/dev/null 2>&1; then
  printf "\n  ${RED}✗ Claude Code not found.${NC}\n"
  echo ""
  echo "  Install Claude Code first:"
  echo "  → https://claude.ai/code"
  echo ""
  echo "  Then re-run this installer."
  echo ""
  exit 1
fi
success "Claude Code found ($(claude --version 2>/dev/null | head -1 || echo 'version unknown'))"

PYTHON=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON="python3"
  success "Python 3 found (settings.json auto-merge enabled)"
else
  warn "Python 3 not found — settings.json will need manual update if it already exists"
fi

# ─── Phase 3: Source detection (clone+run vs curl|bash) ───────────

# Detect if running from a cloned repo or piped from curl
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/hooks/session-stop.sh" ]; then
  REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  HOOKS_SRC="$REPO_DIR/hooks"
  VAULT_SRC="$REPO_DIR/vault-template"
  SETTINGS_SRC="$REPO_DIR/claude-config/settings-hooks-only.json"
else
  # Running via curl | bash — download all needed files to a temp dir
  TMPDIR_INSTALL=$(mktemp -d)
  trap '[ -n "${TMPDIR_INSTALL:-}" ] && rm -rf "$TMPDIR_INSTALL"' EXIT
  info "Downloading files..."
  BASE_URL="https://raw.githubusercontent.com/v60samurai/baazigar-second-brain/main"

  # Hook scripts
  mkdir -p "$TMPDIR_INSTALL/hooks"
  curl -fsSL "$BASE_URL/hooks/session-stop.sh"        -o "$TMPDIR_INSTALL/hooks/session-stop.sh"        || error "Download failed: session-stop.sh. Check your internet connection."
  curl -fsSL "$BASE_URL/hooks/session-start-addon.sh" -o "$TMPDIR_INSTALL/hooks/session-start-addon.sh" || error "Download failed: session-start-addon.sh."
  curl -fsSL "$BASE_URL/hooks/user-prompt-submit.sh"  -o "$TMPDIR_INSTALL/hooks/user-prompt-submit.sh"  || error "Download failed: user-prompt-submit.sh."

  # Settings template
  curl -fsSL "$BASE_URL/claude-config/settings-hooks-only.json" -o "$TMPDIR_INSTALL/settings-hooks-only.json" || error "Download failed: settings-hooks-only.json."

  # Vault template — all files (enumerate explicitly; .gitkeep files create the directory structure)
  mkdir -p \
    "$TMPDIR_INSTALL/vault-template/00-inbox" \
    "$TMPDIR_INSTALL/vault-template/01-projects" \
    "$TMPDIR_INSTALL/vault-template/02-pm/frameworks" \
    "$TMPDIR_INSTALL/vault-template/02-pm/companies" \
    "$TMPDIR_INSTALL/vault-template/02-pm/career" \
    "$TMPDIR_INSTALL/vault-template/03-research" \
    "$TMPDIR_INSTALL/vault-template/04-patterns" \
    "$TMPDIR_INSTALL/vault-template/05-daily"
  curl -fsSL "$BASE_URL/vault-template/CLAUDE.md"               -o "$TMPDIR_INSTALL/vault-template/CLAUDE.md" || error "Download failed: CLAUDE.md."
  curl -fsSL "$BASE_URL/vault-template/04-patterns/frontend.md"  -o "$TMPDIR_INSTALL/vault-template/04-patterns/frontend.md" || error "Download failed: frontend.md."
  curl -fsSL "$BASE_URL/vault-template/04-patterns/backend.md"   -o "$TMPDIR_INSTALL/vault-template/04-patterns/backend.md" || error "Download failed: backend.md."
  # Create empty .gitkeep files for directory structure
  touch \
    "$TMPDIR_INSTALL/vault-template/00-inbox/.gitkeep" \
    "$TMPDIR_INSTALL/vault-template/01-projects/.gitkeep" \
    "$TMPDIR_INSTALL/vault-template/02-pm/frameworks/.gitkeep" \
    "$TMPDIR_INSTALL/vault-template/02-pm/companies/.gitkeep" \
    "$TMPDIR_INSTALL/vault-template/02-pm/career/.gitkeep" \
    "$TMPDIR_INSTALL/vault-template/03-research/.gitkeep" \
    "$TMPDIR_INSTALL/vault-template/05-daily/.gitkeep"

  HOOKS_SRC="$TMPDIR_INSTALL/hooks"
  VAULT_SRC="$TMPDIR_INSTALL/vault-template"
  SETTINGS_SRC="$TMPDIR_INSTALL/settings-hooks-only.json"
fi

HOOKS_DIR="$HOME/.claude/hooks"
SETTINGS="$HOME/.claude/settings.json"
VAULT_DIR="$HOME/Second-Brain"
ADDON_MARKER="# baazigar-second-brain"

# ─── Phase 4: Deploy hooks ─────────────────────────────────────────

echo ""
info "Deploying hooks..."
mkdir -p "$HOOKS_DIR"

for hook in session-stop.sh user-prompt-submit.sh session-start-addon.sh; do
  cp "$HOOKS_SRC/$hook" "$HOOKS_DIR/$hook.tmp"
  chmod +x "$HOOKS_DIR/$hook.tmp"
  mv "$HOOKS_DIR/$hook.tmp" "$HOOKS_DIR/$hook"
done
add_ok "Hook scripts deployed to ~/.claude/hooks/"

# Wire session-start addon
SESSION_START="$HOOKS_DIR/session-start.sh"

if [ -f "$SESSION_START" ]; then
  if grep -q "$ADDON_MARKER" "$SESSION_START" 2>/dev/null; then
    add_ok "session-start.sh already has addon (skipped)"
  else
    printf '\n%s\n%s\n' "$ADDON_MARKER" \
      '[ -f ~/.claude/hooks/session-start-addon.sh ] && . ~/.claude/hooks/session-start-addon.sh' \
      >> "$SESSION_START"
    add_ok "session-start-addon.sh wired into existing session-start.sh"
  fi
else
  cat > "$SESSION_START" << 'STARTEOF'
#!/bin/bash
# session-start.sh — Created by Baazigar Second Brain installer

# baazigar-second-brain
[ -f ~/.claude/hooks/session-start-addon.sh ] && . ~/.claude/hooks/session-start-addon.sh
STARTEOF
  chmod +x "$SESSION_START"
  add_ok "session-start.sh created with addon"
fi

# ─── Phase 5: settings.json auto-merge ────────────────────────────

merge_settings() {
  local settings_file="$1"
  local hooks_json="$2"

  python3 - "$settings_file" "$hooks_json" << 'PYEOF'
import json, sys, os

settings_path = sys.argv[1]
new_hooks_raw = sys.argv[2]

try:
    with open(settings_path) as f:
        existing = json.load(f)
except Exception as e:
    print(f"ERROR: Could not parse {settings_path}: {e}", file=sys.stderr)
    sys.exit(1)

try:
    new_hooks = json.loads(new_hooks_raw)
except Exception as e:
    print(f"ERROR: Could not parse hook template JSON: {e}", file=sys.stderr)
    sys.exit(1)

if "hooks" not in existing:
    existing["hooks"] = {}

OUR_COMMANDS = {
    "Stop":              "bash ~/.claude/hooks/session-stop.sh",
    "UserPromptSubmit":  "bash ~/.claude/hooks/user-prompt-submit.sh",
    "SessionStart":      "bash ~/.claude/hooks/session-start.sh",
}

for event, our_command in OUR_COMMANDS.items():
    if event not in new_hooks or not new_hooks[event]:
        continue
    new_entry = new_hooks[event][0]

    if event not in existing["hooks"]:
        existing["hooks"][event] = [new_entry]
        print(f"  added {event} hook", file=sys.stderr)
    else:
        all_commands = [
            h.get("command", "")
            for entry in existing["hooks"][event]
            for h in entry.get("hooks", [])
        ]
        if our_command in all_commands:
            print(f"  {event} hook already present (skipped)", file=sys.stderr)
        else:
            existing["hooks"][event].append(new_entry)
            print(f"  appended {event} hook", file=sys.stderr)

tmp_path = settings_path + ".baazigar.tmp"
with open(tmp_path, "w") as f:
    json.dump(existing, f, indent=2)
    f.write("\n")
os.replace(tmp_path, settings_path)
print("OK", file=sys.stderr)
PYEOF
}

echo ""
info "Updating settings.json..."
SETTINGS_MANUAL=false

if [ ! -f "$SETTINGS" ]; then
  mkdir -p "$(dirname "$SETTINGS")"
  cp "$SETTINGS_SRC" "$SETTINGS"
  add_ok "settings.json created with all hooks"
elif [ -n "$PYTHON" ]; then
  if ! OUR_HOOKS=$(python3 - "$SETTINGS_SRC" << 'PYEOF'
import json, sys
try:
    with open(sys.argv[1]) as f:
        d = json.load(f)
    print(json.dumps(d["hooks"]))
except Exception as e:
    print(f"Could not read hooks template: {e}", file=sys.stderr)
    raise SystemExit(1)
PYEOF
); then
    add_warn "Could not read hooks template — add hooks manually (see below)"
    SETTINGS_MANUAL=true
  elif merge_settings "$SETTINGS" "$OUR_HOOKS"; then
    add_ok "settings.json updated (hooks merged)"
  else
    add_warn "settings.json merge failed — add hooks manually (see below)"
    SETTINGS_MANUAL=true
  fi
else
  add_warn "settings.json exists but Python 3 unavailable — add hooks manually (see below)"
  SETTINGS_MANUAL=true
fi

# ─── Phase 6: Vault setup ─────────────────────────────────────────

echo ""
info "Setting up Obsidian vault..."

if [ -d "$VAULT_DIR" ]; then
  add_ok "~/Second-Brain already exists (skipped)"
else
  cp -r "$VAULT_SRC" "$VAULT_DIR"
  add_ok "~/Second-Brain vault created from template"
fi

# ─── Phase 7: Final checklist ─────────────────────────────────────

echo ""
echo "  ────────────────────────────────────────"
printf "  ${GREEN}${BOLD}Installation complete${NC}\n"
echo ""

for line in "${CHECKLIST[@]}"; do
  printf "%b\n" "$line"
done

echo ""
printf "  ${BOLD}Next — 2 manual steps:${NC}\n"
echo ""
echo "  1. Install Obsidian (free) → https://obsidian.md"
echo "     Open ~/Second-Brain as your vault"
echo ""
echo "  2. Install Claude Code MCP plugin in Obsidian:"
echo "     Settings › Community plugins › search 'Claude Code MCP' by iansinnott"
echo ""
echo "  Then restart Claude Code."
echo ""

if [ "$SETTINGS_MANUAL" = "true" ]; then
  printf "  ${YELLOW}Manual step required — add these to ~/.claude/settings.json:${NC}\n"
  echo ""
  cat << 'JSONEOF'
  In the "hooks" object, add:

  "Stop": [{"matcher":"","hooks":[{"type":"command","command":"bash ~/.claude/hooks/session-stop.sh"}]}],
  "UserPromptSubmit": [{"matcher":"","hooks":[{"type":"command","command":"bash ~/.claude/hooks/user-prompt-submit.sh"}]}],
  "SessionStart": [{"matcher":"","hooks":[{"type":"command","command":"bash ~/.claude/hooks/session-start.sh"}]}]
JSONEOF
  echo ""
fi

echo "  Optional: export SECOND_BRAIN_ENHANCE=1  (Haiku-enhanced summaries)"
echo "  Uninstall: curl -fsSL https://raw.githubusercontent.com/v60samurai/baazigar-second-brain/main/uninstall.sh | bash"
echo "             (or run ./uninstall.sh if you cloned the repo)"
echo ""
