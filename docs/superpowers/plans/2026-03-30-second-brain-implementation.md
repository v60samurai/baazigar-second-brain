# Second Brain for Claude Code — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a token-efficient, cross-session second brain for Claude Code — public repo replicable by anyone in < 30 minutes.

**Architecture:** Three layers: (1) CONTEXT.md snapshots written at session stop (~200 tokens, always loaded), (2) Obsidian vault queried on-demand via MCP (zero idle cost), (3) behavioral hooks enforcing /clear discipline and warning on vague messages. Kills the live observer that burned 5.6MB/session.

**Tech Stack:** bash (hooks), Haiku API (snapshot writer), Obsidian + iansinnott/obsidian-claude-code-mcp (vault MCP), Claude Code settings.json (hook wiring), Markdown (vault content)

**Spec:** `docs/superpowers/specs/2026-03-30-second-brain-design.md`

---

## File Map

| File | Action | Purpose |
|------|--------|---------|
| `hooks/session-stop.sh` | Create | Writes CONTEXT.md at session end |
| `hooks/session-start.sh` | Modify | Load CONTEXT.md alongside claude-mem (add addon block) |
| `hooks/user-prompt-submit.sh` | Create | Vague message warning (UserPromptSubmit event) |
| `claude-config/settings.json.template` | Create | Settings template with all hooks wired |
| `claude-config/CLAUDE.md` | Create | Global CLAUDE.md template for new users |
| `vault-template/` | Create | Obsidian vault starter structure |
| `vault-template/CLAUDE.md` | Create | Vault conventions for Claude |
| `vault-template/04-patterns/frontend.md` | Create | Starter frontend patterns |
| `vault-template/04-patterns/backend.md` | Create | Starter backend patterns |
| `install.sh` | Create | One-command setup for new users |
| `claude-config/settings-hooks-only.json` | Create | Minimal settings template (hooks only, no opinionated permissions) |
| `docs/manual-setup.md` | Create | Manual settings.json patching instructions for existing users |
| `README.md` | Create | Setup guide |
| `PHILOSOPHY.md` | Create | Why this architecture (for public repo) |

---

## Week Plan

| Day | Tasks | Outcome |
|-----|-------|---------|
| Day 1 | Tasks 1-3 | Observer killed, CONTEXT.md flowing |
| Day 2 | Tasks 4-5 | Obsidian vault live, MCP queryable |
| Day 3 | Task 6 | Behavioral hooks active |
| Day 4 | Tasks 7-8 | Repo packaged, install script working |
| Day 5 | Task 9 | README + PHILOSOPHY, ready to ship |

---

## Task 1: Kill the Live Observer

**The biggest win. Do this first.**

**Files:**
- Modify: `~/.claude/settings.json` — remove/disable observer hook
- Read: `~/.claude/projects/-Users-harshitbadiger--claude-mem-observer-sessions/` (to understand what's running)

- [ ] **Step 1: Check ALL places the observer could be wired**

```bash
# Check hooks section
cat ~/.claude/settings.json | grep -A5 observer
cat ~/.claude/settings.json | grep -A5 "claude-mem"

# Check mcpServers section (observer may run as MCP, not just a hook)
cat ~/.claude/settings.json | python3 -c "import json,sys; d=json.load(sys.stdin); print(json.dumps(d.get('mcpServers', {}), indent=2))"

# Search entire .claude directory
grep -r "observer" ~/.claude/ --include="*.sh" --include="*.json" 2>/dev/null
grep -r "claude-mem" ~/.claude/ --include="*.sh" --include="*.json" 2>/dev/null
```
Expected: Find every entry point for the observer — hooks AND mcpServers.

**Important:** Determine if claude-mem has separate observer and search components. If they share a process, killing the observer hook may also kill the search index. Verify before removing.

- [ ] **Step 2: Disable the observer hook in settings.json**

Open `~/.claude/settings.json`. Find the hook that starts the claude-mem observer (likely in `PostToolUse` or `UserPromptSubmit`). Comment it out or remove it.

If the observer is wired in a separate file, find it:
```bash
find ~/.claude -name "*.sh" | xargs grep -l "observer" 2>/dev/null
find ~/.claude -name "*.json" | xargs grep -l "observer" 2>/dev/null
```

- [ ] **Step 3: Verify observer is no longer launching**

Start a new Claude Code session. Check that no new `.jsonl` file is created in:
```bash
ls -lt ~/.claude/projects/-Users-harshitbadiger--claude-mem-observer-sessions/ | head -5
```
Expected: Timestamp on newest file does not update after your test session.

- [ ] **Step 4: Commit the settings change to dotfiles**

```bash
cd ~/Projects/dotfiles
cp ~/.claude/settings.json ./settings.json
git add settings.json
git commit -m "fix: disable claude-mem live observer (burns 5.6MB/session)"
```

---

## Task 2: Enable AutoDream

**Native Claude Code memory consolidation. Free win.**

- [ ] **Step 1: Open Claude Code and check /memory menu**

In a Claude Code session, type:
```
/memory
```
Look for "AutoDream" toggle.

- [ ] **Step 2: Enable AutoDream**

Toggle AutoDream ON in the `/memory` menu.

If `/dream` returns "Unknown skill", manually add to settings:
```bash
# Check current memory settings
cat ~/.claude/settings.json | grep -A3 memory
```

Add to `~/.claude/settings.json` under the root object:
```json
"memorySettings": {
  "autoDream": true
}
```

- [ ] **Step 3: Verify by running /dream manually**

```
/dream
```
Expected: Claude runs a consolidation pass over your MEMORY.md files. If "Unknown skill" — the feature is server-side gated, skip for now. AutoDream auto-trigger still works even without the manual command.

- [ ] **Step 4: Commit**

```bash
cd ~/Projects/dotfiles
cp ~/.claude/settings.json ./settings.json
git add settings.json
git commit -m "feat: enable AutoDream for automatic MEMORY.md consolidation"
```

---

## Task 3: Build the Session-Stop CONTEXT.md Writer

**Replaces the observer with a single end-of-session write.**

**Files:**
- Create: `hooks/session-stop.sh` (in this repo)
- Create: `~/.claude/hooks/session-stop.sh` (deployed)
- Modify: `~/.claude/settings.json` (wire the hook)

- [ ] **Step 1: Create the repo directory structure**

```bash
mkdir -p ~/Projects/personal/baazigar-second-brain/hooks
cd ~/Projects/personal/baazigar-second-brain
```

- [ ] **Step 2: Write the session-stop hook**

Create `hooks/session-stop.sh`:

```bash
#!/bin/bash
# session-stop.sh
# Fires when Claude Code session ends (Stop event).
# Writes a lightweight CONTEXT.md snapshot for the next session.
# Cost: ~500 Haiku tokens once per session end. Falls back to stub if no summary available.

set -euo pipefail

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Sanitize project name — strip special chars that could inject into prompts
PROJECT_NAME=$(basename "$PROJECT_DIR" | tr -cd '[:alnum:] _-')
CONTEXT_KEY=$(echo "$PROJECT_DIR" | sed 's|/|-|g' | sed 's|^-||')
CONTEXT_FILE="$HOME/.claude/projects/${CONTEXT_KEY}/CONTEXT.md"
CLAUDE_BIN=$(command -v claude 2>/dev/null || echo "claude")

# Stub writer — always works, no AI needed
write_stub() {
  mkdir -p "$(dirname "$CONTEXT_FILE")"
  cat > "$CONTEXT_FILE" << STUBEOF
# Context: ${PROJECT_NAME}
Updated: $(date '+%Y-%m-%d %H:%M')

## Last session
- Stopped at: $(date '+%Y-%m-%d %H:%M') — auto-summary unavailable

## Next
Review last changes and continue.
STUBEOF
  echo "✓ Context stub written (no summary available)" >&2
}

# If CLAUDE_SESSION_SUMMARY is empty or placeholder, skip Haiku and write stub
SESSION_SUMMARY="${CLAUDE_SESSION_SUMMARY:-}"
if [ -z "$SESSION_SUMMARY" ] || [ "$SESSION_SUMMARY" = "No summary available" ]; then
  write_stub
  exit 0
fi

# Build the prompt — pass summary via stdin, not interpolated into string (injection safety)
PROMPT_HEADER="You are writing a CONTEXT.md file for the next Claude Code session.
Project: ${PROJECT_NAME}
Write a summary in exactly this format (under 150 words):

# Context: ${PROJECT_NAME}
Updated: $(date '+%Y-%m-%d %H:%M')

## What we're building
[1 sentence]

## Last session
- Built: [what was completed]
- Decision: [key choice made, or 'none']
- Stopped at: [exact task/file/state]

## Next
[1-2 sentences]

Session summary to use:
---"

# Write CONTEXT.md using Haiku (cheapest model)
mkdir -p "$(dirname "$CONTEXT_FILE")"
printf '%s\n%s' "$PROMPT_HEADER" "$SESSION_SUMMARY" \
  | "$CLAUDE_BIN" -p --model claude-haiku-4-5-20251001 --max-tokens 300 \
  > "$CONTEXT_FILE" 2>/dev/null \
  || write_stub

echo "✓ Context snapshot written to $CONTEXT_FILE" >&2

# Add /clear reminder if session was long (proxy: check file size of session log)
TOOL_CALL_COUNT="${CLAUDE_TOOL_CALL_COUNT:-0}"
if [ "$TOOL_CALL_COUNT" -gt 20 ] 2>/dev/null; then
  echo "" >> "$CONTEXT_FILE"
  echo "> ⚠️  Long session ($TOOL_CALL_COUNT tool calls). Consider /clear at start of next session." >> "$CONTEXT_FILE"
fi
```

- [ ] **Step 3: Make executable and deploy**

```bash
chmod +x ~/Projects/personal/baazigar-second-brain/hooks/session-stop.sh
cp ~/Projects/personal/baazigar-second-brain/hooks/session-stop.sh ~/.claude/hooks/session-stop.sh
# Explicit chmod on specific file only (not *.sh glob)
chmod +x ~/.claude/hooks/session-stop.sh
```

- [ ] **Step 4: Wire the Stop hook in settings.json**

Open `~/.claude/settings.json`. Add `Stop` hook:

```json
"hooks": {
  "SessionStart": [
    {
      "matcher": "",
      "hooks": [
        {
          "type": "command",
          "command": "bash ~/.claude/hooks/session-start.sh"
        }
      ]
    }
  ],
  "Stop": [
    {
      "matcher": "",
      "hooks": [
        {
          "type": "command",
          "command": "bash ~/.claude/hooks/session-stop.sh"
        }
      ]
    }
  ]
}
```

- [ ] **Step 5: Update session-start.sh to load CONTEXT.md**

Open `~/.claude/hooks/session-start.sh`. After the claude-mem injection block, add:

```bash
# Load CONTEXT.md snapshot if exists
PROJECT_DIR=$(pwd)
CONTEXT_KEY=$(echo "$PROJECT_DIR" | sed 's|/|-|g' | sed 's|^-||')
CONTEXT_FILE="$HOME/.claude/projects/${CONTEXT_KEY}/CONTEXT.md"

if [ -f "$CONTEXT_FILE" ]; then
  echo ""
  echo "## Project Context (from last session)"
  cat "$CONTEXT_FILE"
  echo ""
fi
```

- [ ] **Step 6: Test the hook**

Start a Claude Code session, do a few tool calls, then type `/exit`. Check:

```bash
# Find your project's context key
PROJECT_KEY=$(echo "$(pwd)" | sed 's|/|-|g' | sed 's|^-||')
cat ~/.claude/projects/${PROJECT_KEY}/CONTEXT.md
```
Expected: A 5-bullet CONTEXT.md with project name and last session info.

- [ ] **Step 7: Commit**

```bash
cd ~/Projects/personal/baazigar-second-brain
git init
git add hooks/session-stop.sh
git commit -m "feat: session-stop hook writes lightweight CONTEXT.md snapshot"

cd ~/Projects/dotfiles
cp ~/.claude/hooks/session-start.sh ./hooks/session-start.sh
cp ~/.claude/hooks/session-stop.sh ./hooks/session-stop.sh
cp ~/.claude/settings.json ./settings.json
git add hooks/ settings.json
git commit -m "feat: wire session-stop hook and load CONTEXT.md on session start"
```

---

## Task 4: Set Up Obsidian Vault

**Personal knowledge layer. On-demand, zero idle cost.**

- [ ] **Step 1: Install Obsidian**

Download from https://obsidian.md — free, no account needed. macOS: drag to Applications.

- [ ] **Step 2: Copy the vault template**

```bash
cp -r ~/Projects/personal/baazigar-second-brain/vault-template ~/Second-Brain
```

Open Obsidian → "Open folder as vault" → select `~/Second-Brain`.

- [ ] **Step 3: Install the obsidian-claude-code-mcp plugin**

In Obsidian:
1. Settings → Community plugins → Browse
2. Search "Claude Code MCP" (by iansinnott)
3. Install + Enable
4. Settings → Claude Code MCP → note the port (default: 22360)

- [ ] **Step 4: Verify MCP connection from Claude Code**

With Obsidian open, in a Claude Code session:
```
/mcp
```
Expected: `obsidian` server listed as available.

- [ ] **Step 5: Test a query**

In Claude Code:
```
Search my Obsidian vault for any notes on "PM frameworks"
```
Expected: Claude queries vault and returns results (or "no results" if vault is empty — that's correct).

- [ ] **Step 6: Populate starter content**

Copy your existing PM docs, company research, career notes into the appropriate vault folders:
- PM frameworks → `02-pm/frameworks/`
- Company research → `02-pm/companies/`
- Project decisions → `01-projects/{project-name}/decisions.md`

- [ ] **Step 7: Commit vault template to repo**

```bash
cd ~/Projects/personal/baazigar-second-brain
# vault-template already exists from file map
git add vault-template/
git commit -m "feat: add Obsidian vault template with COG-inspired structure"
```

---

## Task 5: Create vault-template Files

**The starter vault content that ships with the public repo.**

**Files:**
- Create: `vault-template/CLAUDE.md`
- Create: `vault-template/04-patterns/frontend.md`
- Create: `vault-template/04-patterns/backend.md`
- Create: `vault-template/.gitkeep` files for empty dirs

- [ ] **Step 1: Write vault-template/CLAUDE.md**

```markdown
# Vault Conventions for Claude

## How to query this vault
- Always use specific search terms, not broad topics
- Cross-reference: "show me patterns related to [topic] in 04-patterns AND decisions in 01-projects"
- When I ask "what do I know about X", search all folders

## Folder purposes
- 00-inbox/ — unsorted captures, process weekly
- 01-projects/ — one subfolder per project, decisions + architecture + retro
- 02-pm/ — PM frameworks, job search, career docs
- 03-research/ — deep research by topic
- 04-patterns/ — code patterns that worked across projects
- 05-daily/ — optional daily notes

## Writing conventions
- Decisions: "We chose X over Y because Z. Trade-off: [what we gave up]."
- Patterns: show the code, not just the description
- Use #tags for cross-linking (e.g. #auth #nextjs #decision)
```

- [ ] **Step 2: Write vault-template/04-patterns/frontend.md**

Create a starter with 2-3 real patterns from your stack (React, Next.js, shadcn). Example structure:

```markdown
# Frontend Patterns

## Server Component data fetching (Next.js 15)
When to use: any page that doesn't need client interactivity
\`\`\`tsx
// app/dashboard/page.tsx
export default async function DashboardPage() {
  const data = await db.query.users.findMany()
  return <UserTable data={data} />
}
\`\`\`
Rule: default to Server Components. Only add "use client" when you need hooks or events.

## shadcn/ui form pattern (React Hook Form + Zod)
...
```

- [ ] **Step 3: Write vault-template/04-patterns/backend.md**

Similar structure for API/DB patterns (tRPC, Drizzle, error handling).

- [ ] **Step 4: Create .gitkeep files**

```bash
touch ~/Projects/personal/baazigar-second-brain/vault-template/00-inbox/.gitkeep
touch ~/Projects/personal/baazigar-second-brain/vault-template/01-projects/.gitkeep
touch ~/Projects/personal/baazigar-second-brain/vault-template/02-pm/.gitkeep
touch ~/Projects/personal/baazigar-second-brain/vault-template/03-research/.gitkeep
touch ~/Projects/personal/baazigar-second-brain/vault-template/05-daily/.gitkeep
```

- [ ] **Step 5: Commit**

```bash
cd ~/Projects/personal/baazigar-second-brain
git add vault-template/
git commit -m "feat: add vault template with CLAUDE.md conventions and starter patterns"
```

---

## Task 6: Build the Vague Message Guard Hook

**Attacks the 578M token vague-message problem at the source.**

**Files:**
- Create: `hooks/user-prompt-submit.sh`
- Modify: `~/.claude/settings.json` (wire UserPromptSubmit hook)

- [ ] **Step 1: Verify UserPromptSubmit event exists in your Claude Code version**

```bash
claude --version
# Check Claude Code docs or run a test hook
```

Check Claude Code hook documentation for available events. If `UserPromptSubmit` is not available, **skip this task for v1** — document it as "coming soon" in README. Do not implement on `PreToolUse` (that event receives tool name/input, not user message text).

- [ ] **Step 2: Write the hook (only if UserPromptSubmit confirmed)**

Create `hooks/user-prompt-submit.sh`:

```bash
#!/bin/bash
# user-prompt-submit.sh
# Fires when user submits a prompt (UserPromptSubmit event).
# Warns when message is too vague. Non-blocking.
# Requires: CLAUDE_USER_PROMPT env var set by Claude Code.

USER_PROMPT="${CLAUDE_USER_PROMPT:-}"

# Skip if no prompt or it's a slash command
if [ -z "$USER_PROMPT" ] || [[ "$USER_PROMPT" == /* ]]; then
  exit 0
fi

# Count words
WORD_COUNT=$(printf '%s' "$USER_PROMPT" | wc -w | tr -d ' ')

if [ "$WORD_COUNT" -lt 5 ]; then
  echo "⚠️  Short message ($WORD_COUNT words) — vague messages burn 100K+ tokens in tool loops." >&2
  echo "   Instead of '$(printf '%s' "$USER_PROMPT" | head -c 30)' try: 'Yes, update [file] and run [test]'" >&2
fi

exit 0
```

- [ ] **Step 3: Make executable and deploy**

```bash
chmod +x ~/Projects/personal/baazigar-second-brain/hooks/user-prompt-submit.sh
cp ~/Projects/personal/baazigar-second-brain/hooks/user-prompt-submit.sh ~/.claude/hooks/user-prompt-submit.sh
```

- [ ] **Step 4: Wire UserPromptSubmit hook in settings.json**

Add to the `hooks` section in `~/.claude/settings.json`:

```json
"UserPromptSubmit": [
  {
    "matcher": "",
    "hooks": [
      {
        "type": "command",
        "command": "bash ~/.claude/hooks/user-prompt-submit.sh"
      }
    ]
  }
]
```

- [ ] **Step 5: Test**

In a Claude Code session, send a short message like "yes".
Expected: Warning printed to stderr before Claude responds.

If no warning appears, check `CLAUDE_USER_PROMPT` is actually set:
```bash
# Temporarily add to hook:
echo "USER_PROMPT='${CLAUDE_USER_PROMPT:-EMPTY}'" >&2
```

- [ ] **Step 6: Commit**

```bash
cd ~/Projects/personal/baazigar-second-brain
git add hooks/user-prompt-submit.sh
git commit -m "feat: user-prompt-submit hook warns on vague messages"

cd ~/Projects/dotfiles
cp ~/.claude/hooks/user-prompt-submit.sh ./hooks/user-prompt-submit.sh
cp ~/.claude/settings.json ./settings.json
git add hooks/ settings.json
git commit -m "feat: wire vague message guard on UserPromptSubmit"
```

---

## Task 7: Build the install.sh Script

**The one-command setup for public repo users.**

**Files:**
- Create: `install.sh`

- [ ] **Step 1: Write install.sh**

```bash
#!/bin/bash
# install.sh — Baazigar Second Brain for Claude Code
# Sets up token-efficient memory system in < 30 minutes
# Requirements: macOS/Linux, Claude Code CLI, bash
#
# REVIEW BEFORE RUNNING: This script copies hook scripts into ~/.claude/hooks/
# and they will execute automatically in Claude Code sessions.
# Read hooks/session-stop.sh and hooks/user-prompt-submit.sh before installing.
#
# TO UNINSTALL:
#   rm ~/.claude/hooks/session-stop.sh
#   rm ~/.claude/hooks/user-prompt-submit.sh
#   rm ~/.claude/hooks/session-start-addon.sh
#   Remove Stop/UserPromptSubmit entries from ~/.claude/settings.json
#   See docs/manual-setup.md for exact settings.json entries to remove.

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info()    { echo -e "${BLUE}→${NC} $1"; }
success() { echo -e "${GREEN}✓${NC} $1"; }
warn()    { echo -e "${YELLOW}⚠${NC}  $1"; }
error()   { echo -e "${RED}✗${NC} $1"; exit 1; }

echo ""
echo "  Baazigar Second Brain for Claude Code"
echo "  ─────────────────────────────────────"
echo ""

# Check prerequisites
command -v claude >/dev/null 2>&1 || error "Claude Code CLI not found. Install from https://claude.ai/code"
command -v bash >/dev/null 2>&1 || error "bash not found"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. Deploy hooks (explicit files, not glob)
info "Deploying hooks..."
mkdir -p ~/.claude/hooks
cp "$REPO_DIR/hooks/session-start-addon.sh" ~/.claude/hooks/session-start-addon.sh
cp "$REPO_DIR/hooks/session-stop.sh" ~/.claude/hooks/session-stop.sh
# Only deploy user-prompt-submit if UserPromptSubmit event is confirmed available
# Uncomment the line below after verifying (see docs/manual-setup.md):
# cp "$REPO_DIR/hooks/user-prompt-submit.sh" ~/.claude/hooks/user-prompt-submit.sh
chmod +x ~/.claude/hooks/session-start-addon.sh
chmod +x ~/.claude/hooks/session-stop.sh
success "Hooks deployed to ~/.claude/hooks/"

# 2. Wire hooks into settings.json
info "Patching ~/.claude/settings.json..."
SETTINGS="$HOME/.claude/settings.json"

if [ ! -f "$SETTINGS" ]; then
  # Template contains ONLY hook wiring — no opinionated permissions
  cp "$REPO_DIR/claude-config/settings-hooks-only.json" "$SETTINGS"
  success "Created settings.json with hook wiring"
else
  warn "settings.json already exists — cannot auto-merge safely."
  warn "Manually add the Stop and SessionStart hook entries."
  warn "See docs/manual-setup.md for the exact JSON to add."
  warn "Skipping settings.json modification."
fi

# 3. Set up vault
info "Setting up Obsidian vault..."
VAULT_DIR="$HOME/Second-Brain"
if [ -d "$VAULT_DIR" ]; then
  warn "~/Second-Brain already exists — skipping vault creation"
else
  cp -r "$REPO_DIR/vault-template" "$VAULT_DIR"
  success "Vault created at ~/Second-Brain"
fi

# 4. Done
echo ""
echo "  ─────────────────────────────────────────"
success "Setup complete!"
echo ""
echo "  Next steps:"
echo "  1. Install Obsidian → open ~/Second-Brain as vault"
echo "  2. Install 'Claude Code MCP' plugin in Obsidian (by iansinnott)"
echo "  3. Enable AutoDream: open Claude Code → /memory → toggle AutoDream"
echo "  4. Add your existing notes to ~/Second-Brain/02-pm/"
echo ""
echo "  If settings.json already existed, see docs/manual-setup.md"
echo "  Estimated token savings: 60-80% on session start"
echo "  See README.md for full usage guide."
echo ""
```

- [ ] **Step 2: Make executable**

```bash
chmod +x ~/Projects/personal/baazigar-second-brain/install.sh
```

- [ ] **Step 3: Test install.sh on a clean state**

```bash
# Temporarily rename hooks to simulate fresh install
mv ~/.claude/hooks ~/.claude/hooks.bak
cd ~/Projects/personal/baazigar-second-brain
./install.sh
```
Expected: All steps succeed, hooks deployed, vault created.

Restore:
```bash
rm -rf ~/.claude/hooks
mv ~/.claude/hooks.bak ~/.claude/hooks
```

- [ ] **Step 4: Commit**

```bash
cd ~/Projects/personal/baazigar-second-brain
git add install.sh
git commit -m "feat: add one-command install.sh for public repo setup"
```

---

## Task 8: Create claude-config Templates

**The settings.json template and CLAUDE.md for new users.**

**Files:**
- Create: `claude-config/settings.json.template`
- Create: `claude-config/CLAUDE.md`

- [ ] **Step 1: Create claude-config/settings-hooks-only.json**

This template is for users with NO existing settings.json. It contains ONLY hook wiring — no opinionated permission rules that would break users with different toolchains.

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "bash ~/.claude/hooks/session-start.sh"
          }
        ]
      }
    ],
    "Stop": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "bash ~/.claude/hooks/session-stop.sh"
          }
        ]
      }
    ]
  }
}
```

Note: `UserPromptSubmit` hook is intentionally omitted until verified. Users can add it manually per `docs/manual-setup.md`.

- [ ] **Step 1b: Create docs/manual-setup.md**

```markdown
# Manual Setup Guide

Use this if you already have a ~/.claude/settings.json and install.sh skipped the settings patch.

## Add to your existing settings.json

Open ~/.claude/settings.json and add these entries to the "hooks" object:

### SessionStart hook (if you don't already have one)
\`\`\`json
"SessionStart": [
  {
    "matcher": "",
    "hooks": [{ "type": "command", "command": "bash ~/.claude/hooks/session-start.sh" }]
  }
]
\`\`\`

### Stop hook (new — writes CONTEXT.md)
\`\`\`json
"Stop": [
  {
    "matcher": "",
    "hooks": [{ "type": "command", "command": "bash ~/.claude/hooks/session-stop.sh" }]
  }
]
\`\`\`

### UserPromptSubmit hook (optional — verify event name first)
\`\`\`json
"UserPromptSubmit": [
  {
    "matcher": "",
    "hooks": [{ "type": "command", "command": "bash ~/.claude/hooks/user-prompt-submit.sh" }]
  }
]
\`\`\`

## Uninstall

Remove these files:
- ~/.claude/hooks/session-stop.sh
- ~/.claude/hooks/user-prompt-submit.sh
- ~/.claude/hooks/session-start-addon.sh

Remove these entries from ~/.claude/settings.json:
- The Stop hook entry above
- The UserPromptSubmit hook entry above (if added)
\`\`\`
```

- [ ] **Step 2: Create claude-config/CLAUDE.md**

A minimal, token-dense global CLAUDE.md template. Includes placeholders users fill in. No opinionated stack rules — those go in project-level CLAUDE.md.

```markdown
# Global Claude Config

## Identity
[Your name/handle]. [Your role e.g. "Full-stack PM builder"].
Claude is your CTO. You decide what. Claude decides how.

## Session Rules
- /clear after 15 turns. Paste a 2-sentence summary as first message.
- Point to specific files: @src/file.ts not "find my auth code"
- Short messages (< 5 words) burn 100K+ tokens. Be specific.

## Stack
[Fill in your primary stack — language, framework, package manager, test runner]

## Memory System
- Session snapshots: auto-written to ~/.claude/projects/*/CONTEXT.md on stop
- Vault queries: Open Obsidian first, then ask Claude to search ~/Second-Brain
- AutoDream: ON (consolidates MEMORY.md files every 24h automatically)

## Conventions
[Fill in your coding conventions — commit format, naming, etc.]
```

Note: No `permissions` block in this template. Users should add their own allow/deny rules based on their toolchain. See Claude Code docs for permission syntax.

- [ ] **Step 3: Commit**

```bash
cd ~/Projects/personal/baazigar-second-brain
git add claude-config/
git commit -m "feat: add settings.json template and CLAUDE.md for new users"
```

---

## Task 9: README + PHILOSOPHY + Ship

**The public face of the repo.**

- [ ] **Step 1: Write README.md**

Cover: what it is, token savings evidence, prerequisites, install in < 30 min, folder structure, usage patterns (CONTEXT.md, Obsidian queries, /clear discipline).

Include the metrics table from the spec. Add a "Before/After" section showing the token burn difference.

- [ ] **Step 2: Write PHILOSOPHY.md**

The "why" behind each architectural choice:
- Why kill the live observer (not just pause it)
- Why Obsidian on-demand vs auto-loaded MCP
- Why 3 layers instead of 1 complex system
- Why behavioral hooks, not just documentation

- [ ] **Step 3: Initialize git repo and push to GitHub**

```bash
cd ~/Projects/personal/baazigar-second-brain
git add README.md PHILOSOPHY.md
git commit -m "docs: add README and PHILOSOPHY for public release"

# Create public repo
gh repo create baazigar-second-brain --public --source=. --push
```

- [ ] **Step 4: Tag v1.0.0**

```bash
git tag -a v1.0.0 -m "v1.0.0 — Initial release: session snapshots, Obsidian vault, behavioral hooks"
git push origin v1.0.0
```

- [ ] **Step 5: Verify install works on fresh clone**

```bash
cd /tmp
gh repo clone v60samurai/baazigar-second-brain test-install
cd test-install
./install.sh
```
Expected: All steps succeed without errors.

---

## Day-by-Day Schedule

### Day 1 (30 min) — Stop the bleeding
- [ ] Task 1: Kill observer
- [ ] Task 2: Enable AutoDream
- [ ] Task 3: Session-stop hook (CONTEXT.md writer)

**Checkpoint:** Verify observer is dead. Verify CONTEXT.md writes on session stop.

### Day 2 (2 hrs) — Obsidian vault live
- [ ] Task 4: Install Obsidian + MCP plugin
- [ ] Task 5: vault-template files

**Checkpoint:** Query vault from Claude Code successfully.

### Day 3 (1 hr) — Behavioral enforcement
- [ ] Task 6: Vague message guard hook

**Checkpoint:** Short message triggers warning in terminal.

### Day 4 (2 hrs) — Package for public
- [ ] Task 7: install.sh
- [ ] Task 8: claude-config templates

**Checkpoint:** install.sh runs end-to-end without errors.

### Day 5 (1 hr) — Ship
- [ ] Task 9: README + PHILOSOPHY + push to GitHub

**Checkpoint:** Fresh clone + ./install.sh works in < 30 minutes.

---

## Testing Checklist

After all tasks complete:

- [ ] Observer session files stop growing (check timestamps)
- [ ] CONTEXT.md written after every real session
- [ ] CONTEXT.md loaded in system reminder at session start (< 200 tokens)
- [ ] Obsidian vault queryable via Claude Code
- [ ] Short messages trigger warning
- [ ] install.sh succeeds on clean machine
- [ ] README explains setup clearly for non-technical users
- [ ] Total session-start tokens < 500 (measure with `/token-count` or CMEM stats)
