# Easy Installer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the current fragile bash installer with a single-command installer that handles settings.json auto-merge, prints a ✅/⚠️ checklist, requires zero manual JSON editing, and reduces post-install steps to only: install Obsidian + connect MCP.

**Architecture:** The installer is a single `install.sh` that (1) runs pre-flight checks including Claude Code detection, (2) deploys hooks, (3) auto-merges settings.json via an embedded Python snippet, (4) creates the vault, and (5) prints a clear checklist. All failure cases print inline fix instructions — no external docs linked. `docs/manual-setup.md` is removed.

**Tech Stack:** bash, Python 3 (stdlib only — `json` module), Claude Code CLI

---

## File Map

| File | Action | Responsibility |
|------|--------|---------------|
| `install.sh` | **Rewrite** | Pre-flight, hook deploy, JSON merge, vault setup, checklist output |
| `uninstall.sh` | **Update** | Auto-remove hooks from settings.json (symmetric with install); remove manual-setup.md reference |
| `docs/manual-setup.md` | **Delete** | Replaced by inline error messages in installer |
| `README.md` | **Update** | Update Quick Start + Post-Install sections; remove manual-setup.md link; reduce post-install to 2 steps |

---

## Task 1: Rewrite install.sh

**Files:**
- Modify: `install.sh`

The new script has 5 clearly separated phases. Implement them in order.

### Phase 1 — Pre-flight checks

- [ ] **Step 1.1: Replace the file header and color/helper setup**

Keep color variables and `info`/`success`/`warn`/`error` helpers. Add a `step_ok` and `step_warn` helper for the final checklist:

```bash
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
```

- [ ] **Step 1.2: Add Claude Code pre-flight check**

```bash
echo ""
printf "  ${BOLD}Baazigar Second Brain for Claude Code${NC}\n"
echo "  ────────────────────────────────────────"
echo ""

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
```

- [ ] **Step 1.3: Add Python 3 pre-flight check**

```bash
PYTHON=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON="python3"
  success "Python 3 found (settings.json auto-merge enabled)"
else
  warn "Python 3 not found — settings.json will need manual update if it already exists"
fi
```

### Phase 2 — Determine repo dir (supports both curl|bash and clone+run)

- [ ] **Step 1.4: Detect repo directory**

When piped via `curl | bash`, `BASH_SOURCE[0]` is empty. Handle both cases:

```bash
# Detect if running from a cloned repo or piped from curl
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/hooks/session-stop.sh" ]; then
  REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  HOOKS_SRC="$REPO_DIR/hooks"
  VAULT_SRC="$REPO_DIR/vault-template"
  SETTINGS_SRC="$REPO_DIR/claude-config/settings-hooks-only.json"
else
  # Running via curl | bash — download all needed files to a temp dir
  TMPDIR_INSTALL=$(mktemp -d)
  trap 'rm -rf "$TMPDIR_INSTALL"' EXIT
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
  curl -fsSL "$BASE_URL/vault-template/CLAUDE.md"              -o "$TMPDIR_INSTALL/vault-template/CLAUDE.md"
  curl -fsSL "$BASE_URL/vault-template/04-patterns/frontend.md" -o "$TMPDIR_INSTALL/vault-template/04-patterns/frontend.md"
  curl -fsSL "$BASE_URL/vault-template/04-patterns/backend.md"  -o "$TMPDIR_INSTALL/vault-template/04-patterns/backend.md"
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
```

### Phase 3 — Deploy hooks

- [ ] **Step 1.5: Deploy hook scripts**

```bash
echo ""
info "Deploying hooks..."
mkdir -p "$HOOKS_DIR"

cp "$HOOKS_SRC/session-stop.sh"        "$HOOKS_DIR/session-stop.sh"        && chmod +x "$HOOKS_DIR/session-stop.sh"
cp "$HOOKS_SRC/user-prompt-submit.sh"  "$HOOKS_DIR/user-prompt-submit.sh"  && chmod +x "$HOOKS_DIR/user-prompt-submit.sh"
cp "$HOOKS_SRC/session-start-addon.sh" "$HOOKS_DIR/session-start-addon.sh" && chmod +x "$HOOKS_DIR/session-start-addon.sh"
add_ok "Hook scripts deployed to ~/.claude/hooks/"
```

- [ ] **Step 1.6: Wire session-start addon (unchanged logic, update source paths)**

```bash
SESSION_START="$HOOKS_DIR/session-start.sh"

if [ -f "$SESSION_START" ]; then
  if grep -q "$ADDON_MARKER" "$SESSION_START" 2>/dev/null; then
    add_ok "session-start.sh already has addon (skipped)"
  else
    printf '\n%s\n%s\n' "$ADDON_MARKER" \
      '[ -f ~/.claude/hooks/session-start-addon.sh ] && source ~/.claude/hooks/session-start-addon.sh' \
      >> "$SESSION_START"
    add_ok "session-start-addon.sh wired into existing session-start.sh"
  fi
else
  cat > "$SESSION_START" << 'STARTEOF'
#!/bin/bash
# session-start.sh — Created by Baazigar Second Brain installer

# baazigar-second-brain
[ -f ~/.claude/hooks/session-start-addon.sh ] && source ~/.claude/hooks/session-start-addon.sh
STARTEOF
  chmod +x "$SESSION_START"
  add_ok "session-start.sh created with addon"
fi
```

### Phase 4 — settings.json auto-merge

This is the core new behavior. The Python snippet does a safe deep-merge of only the hooks we own.

- [ ] **Step 1.7: Write the settings.json merge function**

```bash
merge_settings() {
  local settings_file="$1"
  local hooks_json="$2"  # JSON string of hooks to merge in

  python3 - "$settings_file" "$hooks_json" << 'PYEOF'
import json, sys, os, tempfile

settings_path = sys.argv[1]
new_hooks_raw = sys.argv[2]

# Parse existing settings
try:
    with open(settings_path) as f:
        existing = json.load(f)
except Exception as e:
    print(f"ERROR: Could not parse {settings_path}: {e}", file=sys.stderr)
    sys.exit(1)

new_hooks = json.loads(new_hooks_raw)

# Ensure hooks key exists
if "hooks" not in existing:
    existing["hooks"] = {}

# For each hook event we own, merge by appending if our command isn't already there
OUR_COMMANDS = {
    "Stop":              "bash ~/.claude/hooks/session-stop.sh",
    "UserPromptSubmit":  "bash ~/.claude/hooks/user-prompt-submit.sh",
    "SessionStart":      "bash ~/.claude/hooks/session-start.sh",
}

for event, our_command in OUR_COMMANDS.items():
    new_entry = new_hooks[event][0]  # our entry from settings-hooks-only.json

    if event not in existing["hooks"]:
        # Event doesn't exist at all — add it
        existing["hooks"][event] = [new_entry]
        print(f"  added {event} hook", file=sys.stderr)
    else:
        # Event exists — check if our command is already in any hook entry
        all_commands = [
            h.get("command", "")
            for entry in existing["hooks"][event]
            for h in entry.get("hooks", [])
        ]
        if our_command in all_commands:
            print(f"  {event} hook already present (skipped)", file=sys.stderr)
        else:
            # Append our entry
            existing["hooks"][event].append(new_entry)
            print(f"  appended {event} hook", file=sys.stderr)

# Write atomically
tmp_path = settings_path + ".baazigar.tmp"
with open(tmp_path, "w") as f:
    json.dump(existing, f, indent=2)
    f.write("\n")
os.replace(tmp_path, settings_path)
print("OK", file=sys.stderr)
PYEOF
}
```

- [ ] **Step 1.8: Call merge_settings or create fresh settings.json**

```bash
echo ""
info "Updating settings.json..."
SETTINGS_MANUAL=false

if [ ! -f "$SETTINGS" ]; then
  mkdir -p "$(dirname "$SETTINGS")"
  cp "$SETTINGS_SRC" "$SETTINGS"
  add_ok "settings.json created with all hooks"
elif [ -n "$PYTHON" ]; then
  # Extract hooks JSON using Python (only called when Python is confirmed available)
  OUR_HOOKS=$(python3 -c "import json,sys; d=json.load(open('$SETTINGS_SRC')); print(json.dumps(d['hooks']))")
  MERGE_OUTPUT=$(merge_settings "$SETTINGS" "$OUR_HOOKS" 2>&1)
  if echo "$MERGE_OUTPUT" | grep -q "^ERROR"; then
    add_warn "settings.json merge failed — add hooks manually (see inline instructions below)"
    SETTINGS_MANUAL=true
  else
    add_ok "settings.json updated (hooks merged)"
    SETTINGS_MANUAL=false
  fi
else
  add_warn "settings.json exists but Python 3 unavailable — add hooks manually (see below)"
  SETTINGS_MANUAL=true
fi
```

### Phase 5 — Vault setup + final checklist

- [ ] **Step 1.9: Set up vault**

```bash
echo ""
info "Setting up Obsidian vault..."

if [ -d "$VAULT_DIR" ]; then
  add_ok "~/Second-Brain already exists (skipped)"
else
  cp -r "$VAULT_SRC" "$VAULT_DIR"
  # Copy any additional vault directories that curl mode may not have fetched
  add_ok "~/Second-Brain vault created from template"
fi
```

- [ ] **Step 1.10: Print final checklist**

```bash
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

# Inline manual instructions if settings merge failed
if [ "${SETTINGS_MANUAL:-false}" = "true" ]; then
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
echo "  Uninstall: bash uninstall.sh"
echo ""
```

---

## Task 2: Update uninstall.sh

**Files:**
- Modify: `uninstall.sh`

- [ ] **Step 2.1: Read current uninstall.sh**

```bash
cat uninstall.sh
```

- [ ] **Step 2.2: Add Python-based settings.json hook removal**

The uninstaller must be symmetric with the installer: if the installer auto-merges hooks in, the uninstaller auto-removes them. Add this function and call it in uninstall.sh, replacing any "edit settings.json manually" instructions:

```bash
remove_hooks_from_settings() {
  local settings_file="$1"
  [ -f "$settings_file" ] || return 0

  python3 - "$settings_file" << 'PYEOF'
import json, sys, os

settings_path = sys.argv[1]

OUR_COMMANDS = {
    "bash ~/.claude/hooks/session-stop.sh",
    "bash ~/.claude/hooks/user-prompt-submit.sh",
    "bash ~/.claude/hooks/session-start.sh",
}

try:
    with open(settings_path) as f:
        data = json.load(f)
except Exception as e:
    print(f"Could not parse {settings_path}: {e}", file=sys.stderr)
    sys.exit(0)  # Non-fatal on uninstall

hooks = data.get("hooks", {})
changed = False

for event in list(hooks.keys()):
    filtered = []
    for entry in hooks[event]:
        new_inner = [h for h in entry.get("hooks", []) if h.get("command") not in OUR_COMMANDS]
        if new_inner != entry.get("hooks", []):
            changed = True
        if new_inner:
            entry = dict(entry)
            entry["hooks"] = new_inner
            filtered.append(entry)
        # If all hooks in this entry were ours, drop the whole entry
    hooks[event] = filtered
    # If the event list is now empty, remove it
    if not hooks[event]:
        del hooks[event]
        changed = True

if changed:
    tmp_path = settings_path + ".baazigar.tmp"
    with open(tmp_path, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(tmp_path, settings_path)
    print("Hooks removed from settings.json", file=sys.stderr)
else:
    print("No baazigar hooks found in settings.json", file=sys.stderr)
PYEOF
}
```

Then in the uninstall body, replace any manual settings.json instruction with:

```bash
if command -v python3 >/dev/null 2>&1; then
  remove_hooks_from_settings "$HOME/.claude/settings.json"
  success "Hooks removed from settings.json"
else
  warn "Python 3 not found — manually remove Stop, UserPromptSubmit, SessionStart hooks from ~/.claude/settings.json"
fi
```

- [ ] **Step 2.3: Remove any reference to docs/manual-setup.md**

```bash
grep -n "manual-setup" uninstall.sh
```

Remove or replace each line found.

- [ ] **Step 2.4: Commit uninstall.sh change**

```bash
git add uninstall.sh
git commit -m "fix: auto-remove hooks from settings.json on uninstall; remove manual-setup.md reference"
```

---

## Task 3: Delete docs/manual-setup.md

**Files:**
- Delete: `docs/manual-setup.md`

- [ ] **Step 3.1: Delete the file**

```bash
rm docs/manual-setup.md
git rm docs/manual-setup.md
```

- [ ] **Step 3.2: Verify no other files reference it**

```bash
grep -r "manual-setup" . --include="*.md" --include="*.sh" --include="*.json"
```

Fix any remaining references found.

- [ ] **Step 3.3: Commit deletion**

```bash
git commit -m "remove: manual-setup.md replaced by inline installer messages"
```

---

## Task 4: Update README.md

**Files:**
- Modify: `README.md`

- [ ] **Step 4.1: Update Quick Start section**

Replace the current Quick Start block with:

```markdown
## Quick Start

**Option 1 — One command (no git required):**
```bash
curl -fsSL https://raw.githubusercontent.com/v60samurai/baazigar-second-brain/main/install.sh | bash
```

**Option 2 — Clone and run:**
```bash
git clone https://github.com/v60samurai/baazigar-second-brain.git
cd baazigar-second-brain
./install.sh
```

The installer handles everything automatically: hook deployment, settings.json merge, and vault creation. If it can't find Claude Code, it tells you exactly where to get it.
```

- [ ] **Step 4.2: Update Post-Install Steps section**

Replace the current 7-step list with:

```markdown
## Post-Install Steps

Two manual steps the installer can't do for you:

1. **Install Obsidian** → [obsidian.md](https://obsidian.md) (free, no account)
   Open `~/Second-Brain` as your vault.

2. **Install Claude Code MCP plugin** in Obsidian
   Settings › Community plugins › search **"Claude Code MCP"** by iansinnott

Then restart Claude Code. That's it.
```

- [ ] **Step 4.3: Remove all references to docs/manual-setup.md in README**

```bash
grep -n "manual-setup" README.md
```

Remove or rewrite each line found.

- [ ] **Step 4.4: Commit README changes**

```bash
git add README.md
git commit -m "docs: simplify installation — 2 post-install steps, curl one-liner"
```

---

## Task 5: Full commit of new install.sh

- [ ] **Step 5.1: Test install.sh locally (clone+run path)**

```bash
# Dry run — check it reaches the checklist without error
bash install.sh
```

Expected: checklist prints, no "manual-setup.md" mentioned, 2 post-install steps shown.

- [ ] **Step 5.2: Verify idempotency — run install.sh a second time**

```bash
bash install.sh
```

Expected: all checklist items show "already present / skipped", no errors, no duplicates in settings.json.

- [ ] **Step 5.3: Verify settings.json is valid JSON after merge**

```bash
python3 -c "import json; json.load(open('$HOME/.claude/settings.json')); print('valid')"
```

Expected: `valid`

- [ ] **Step 5.4: Test malformed settings.json fallback**

```bash
# Save real settings, inject bad JSON, run installer, verify graceful fallback
cp "$HOME/.claude/settings.json" /tmp/settings-backup.json
echo "not valid json" > "$HOME/.claude/settings.json"
bash install.sh
# Expect: ⚠️ warning + inline manual JSON instructions printed, no crash
cp /tmp/settings-backup.json "$HOME/.claude/settings.json"
```

Expected: installer completes with a `⚠️` checklist entry for settings.json, prints the manual JSON snippet inline, does not abort.

- [ ] **Step 5.5: Commit install.sh**

```bash
git add install.sh
git commit -m "feat: rewrite installer — auto settings merge, curl support, 2-step post-install"
```

---

## Task 6: Push and verify

- [ ] **Step 6.1: Push to GitHub**

```bash
git push origin main
```

- [ ] **Step 6.2: Test curl | bash path**

```bash
curl -fsSL https://raw.githubusercontent.com/v60samurai/baazigar-second-brain/main/install.sh | bash
```

Expected: same checklist output as local run.

- [ ] **Step 6.3: Test Claude Code missing pre-flight**

```bash
# Use PATH override — no sudo required, no binary moved
PATH="" bash install.sh
```

Expected: installer exits cleanly with install URL, no partial state written (no files in `~/.claude/hooks/` created during this run).

---

## Definition of Done

- `curl ... | bash` works with no git required; full vault directory structure created
- Existing settings.json is auto-merged, not skipped; `OUR_HOOKS` extraction only runs when Python is available
- Post-install instructions show exactly 2 steps (Obsidian + MCP)
- Missing Claude Code prints install URL and exits cleanly (tested via `PATH="" bash install.sh`)
- Running installer twice produces no duplicates and no errors
- Malformed settings.json triggers ⚠️ warning + inline manual JSON, not a crash
- `uninstall.sh` auto-removes hooks from settings.json (symmetric with install)
- `docs/manual-setup.md` is gone; no file references it
- README Quick Start shows the curl one-liner and 2-step post-install
