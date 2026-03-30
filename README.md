# Baazigar Second Brain for Claude Code

Token-efficient, cross-session memory system for Claude Code. Replaces a 5.6 MB live observer with a 200-token snapshot. Three layers: session snapshots, on-demand knowledge vault, and behavioral enforcement hooks.

---

## Table of Contents

- [The Problem](#the-problem)
- [The Solution](#the-solution)
- [Results](#results)
- [Quick Start](#quick-start)
- [Post-Install Steps](#post-install-steps)
- [How It Works](#how-it-works)
- [Project Structure](#project-structure)
- [Which Model to Use](#which-model-to-use)
- [Best Practices](#best-practices)
- [Testing Guide](#testing-guide)
- [Philosophy](#philosophy)
- [Customization](#customization)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Uninstall](#uninstall)
- [License](#license)

---

## The Problem

Claude Code re-reads entire conversation history on every message. 99.7% of tokens are context re-reads, not output. Three root causes:

1. **Live observer burn** -- claude-mem observer hits context limit multiple times per session (5.6 MB, 460 messages). Each restart re-loads a growing summary blob.
2. **Long conversations** -- sessions grow 6.2x more expensive without `/clear` discipline.
3. **Vague messages** -- short messages ("yes", "do it", "fix") burn 578M tokens/month as Claude loops trying to figure out intent.

A "second brain" that adds more context makes these problems worse -- unless it's surgical. Load only what's needed, only when needed.

---

## The Solution

Three independent layers, each solving one problem:

```
+-------------------------------------------------------------+
|  LAYER 1: Session Snapshots (always loaded, ~200 tokens)     |
|  ~/.claude/projects/*/CONTEXT.md                             |
|  Written by Stop hook, read by SessionStart hook             |
+-------------------------------------------------------------+
|  LAYER 2: Obsidian Vault (on-demand, 0 tokens idle)          |
|  ~/Second-Brain/ vault via MCP                               |
|  Query only when you need it. Close Obsidian = 0 cost.       |
+-------------------------------------------------------------+
|  LAYER 3: Behavioral Hooks (automatic enforcement)           |
|  Vague message warnings. /clear reminders. AutoDream.        |
|  Shell scripts, not loaded context. 0 token overhead.        |
+-------------------------------------------------------------+
```

Each layer can fail independently. If Obsidian is closed, layers 1 and 3 still work. If the Stop hook fails, a stub fallback writes a minimal snapshot.

---

## Results

| Metric | Before | After | Savings |
|--------|--------|-------|---------|
| Session start tokens | ~2000 | ~200 | **90%** |
| Per-message overhead | ~2000 tokens | ~200 tokens | **90%** |
| Observer session size | 5.6 MB | 0 | **100%** |
| Idle MCP cost | continuous | 0 | **100%** |
| Vague message waste | 578M tokens/mo | reduced | **~80%** |

**The math for a typical 30-turn session:**

```
Before: 2000 tokens x 30 turns = 60,000 tokens (just observer overhead)
After:  200 tokens x 30 turns  = 6,000 tokens (context snapshot only)

Savings per session: ~54,000 tokens
Savings per month (10 sessions/day): ~16.2M tokens
```

---

## Quick Start

```bash
git clone https://github.com/v60samurai/baazigar-second-brain.git
cd baazigar-second-brain
./install.sh
```

The installer:
1. Deploys three hook scripts to `~/.claude/hooks/`
2. Adds a `source` line to your existing `session-start.sh` (or creates one)
3. Wires hooks into `~/.claude/settings.json` (or warns if it already exists)
4. Creates `~/Second-Brain` Obsidian vault from template

**Already have a settings.json?** The installer won't auto-merge (JSON merge in bash is fragile). It warns and points you to [docs/manual-setup.md](docs/manual-setup.md) for the exact JSON to copy-paste.

---

## Post-Install Steps

These are manual, one-time actions the installer can't do for you:

1. **Restart Claude Code** to load the new hooks
2. **Add hooks to settings.json** if the installer warned (see [docs/manual-setup.md](docs/manual-setup.md))
3. **Kill the live observer** -- remove the claude-mem observer hook from your settings.json if you have one
4. **Install Obsidian** from [obsidian.md](https://obsidian.md) (free, no account needed)
5. Open `~/Second-Brain` as vault in Obsidian
6. Install **Claude Code MCP** plugin in Obsidian (Settings > Community plugins > search "Claude Code MCP" by iansinnott)
7. **Enable AutoDream** in Claude Code: run `/memory` and toggle AutoDream ON

---

## How It Works

### Layer 1: Session Snapshots

When your Claude Code session ends, the `session-stop.sh` hook writes a `CONTEXT.md` file:

```markdown
# Context: my-project
Updated: 2026-03-30 14:30

## Last session
- Built: session-stop hook, install script
- Decision: Haiku API is opt-in, default uses env var
- Stopped at: writing README

## Next
Continue with end-to-end testing.

> Long session (34 tool calls). Consider /clear at start of next session.
```

Next session, `session-start-addon.sh` loads this into Claude's context. ~200 tokens instead of ~2000.

**How the summary gets there:**
1. Claude Code sets `CLAUDE_SESSION_SUMMARY` env var on session stop
2. The hook reads it and writes a structured CONTEXT.md
3. If the env var is empty (older Claude Code versions), a stub is written with timestamp + "check git log"

**Enhanced mode (optional):** Set `SECOND_BRAIN_ENHANCE=1` to use Haiku for richer, structured summaries. Costs ~500 Haiku tokens per session end. Requires a Claude API key. Default mode needs no API key.

### Layer 2: Obsidian Vault

Your `~/Second-Brain` vault is plain markdown, organized for Claude queries:

```
~/Second-Brain/
  CLAUDE.md              Vault conventions for Claude
  00-inbox/              Quick captures, unsorted
  01-projects/           Per-project decisions, architecture, retros
    my-app/
      decisions.md       "We chose X over Y because Z"
      architecture.md    System diagram, data flows
      retrospective.md   What broke, what we learned
  02-pm/                 PM frameworks, job search, career
    frameworks/
    companies/
    career/
  03-research/           Deep research by topic
  04-patterns/           Code patterns that worked across projects
    frontend.md          React, Next.js, shadcn patterns
    backend.md           API, database, server action patterns
  05-daily/              Optional daily notes
```

**How to use it:**

```
You: What patterns do I have for form validation?

Claude: Searching your vault for "form validation"...

Found in 04-patterns/frontend.md:
  ## Form pattern (React Hook Form + Zod)
  Rule: Zod schema is the source of truth. Infer TypeScript types from it.

You: What did we decide about auth in the dashboard project?

Claude: Found in 01-projects/dashboard/decisions.md:
  We chose Lucia + Arctic over NextAuth because:
  - Full control over session storage (PostgreSQL, not JWT)
  Trade-off: more setup code, but we own the session table.
```

**Why on-demand?** Every connected MCP server adds tool definitions to every message. 5 servers = 5x overhead on every exchange, even idle. Open Obsidian when you need to query, close it when done. Zero idle cost.

**Fallback:** The vault is plain `.md` files. If the MCP plugin breaks, `grep -r "query" ~/Second-Brain/` works. No lock-in.

### Layer 3: Behavioral Hooks

- **Vague message guard** (`user-prompt-submit.sh`): Warns when messages are under 5 words. Non-blocking.
  ```
  second-brain: short message (1 words). Vague messages burn 100K+ tokens in tool loops.
    Instead of 'yes' try: 'Yes, update [file] and run [test]'
  ```
- **/clear reminder**: CONTEXT.md appends a warning when sessions exceed 20 tool calls.
- **AutoDream**: Native Claude Code feature. Consolidates MEMORY.md files every 24h after 5+ sessions.

---

## Project Structure

```
baazigar-second-brain/
  install.sh                     One-command setup
  uninstall.sh                   Clean removal (reverses install exactly)
  LICENSE                        MIT

  hooks/
    session-stop.sh              Stop hook: writes CONTEXT.md at session end
    session-start-addon.sh       SessionStart addon: loads CONTEXT.md
    user-prompt-submit.sh        UserPromptSubmit: vague message guard

  vault-template/                Obsidian vault starter (copied to ~/Second-Brain)
    CLAUDE.md                    Query conventions for Claude
    00-inbox/.gitkeep            Unsorted captures
    01-projects/.gitkeep         Per-project decision logs
    02-pm/                       PM frameworks, career, companies
    03-research/.gitkeep         Deep research notes
    04-patterns/
      frontend.md                React/Next.js/shadcn starter patterns
      backend.md                 API/DB/tRPC starter patterns
    05-daily/.gitkeep            Optional daily notes

  claude-config/
    settings-hooks-only.json     Minimal settings.json (hooks only, no permissions)
    CLAUDE.md                    Global CLAUDE.md template for new users

  docs/
    manual-setup.md              Manual settings.json patching guide

  examples/
    CONTEXT.md                   Real session snapshot output
    vault-query.md               Vault query conversation example
    token-savings.md             Before/after token math

  PHILOSOPHY.md                  Architectural decisions and why
```

**Key design:** No opinions about permissions, toolchains, or plugins in the settings template. It contains ONLY hook wiring. Your settings.json, your rules.

---

## Which Model to Use

Claude Code supports multiple models. The second brain works with all of them, but your model choice affects token efficiency differently:

### For daily coding work: **Sonnet**

Use Sonnet for 80% of your work. It's fast, cheap, and handles most tasks well:
- File edits, boilerplate, simple components
- Multi-file features, debugging, refactoring
- Running tests, code review
- PM work (PRDs, strategies, analysis)

The second brain's token savings matter most here because Sonnet sessions are high-volume. 90% less overhead per message compounds across dozens of daily sessions.

### For architecture and planning: **Opus**

Use Opus for decisions that last:
- System architecture and design
- Subtle bugs that Sonnet misses
- Planning multi-session work
- Writing CLAUDE.md and project conventions

Opus sessions are fewer but longer. The `/clear` reminder in CONTEXT.md is especially valuable here -- Opus sessions tend to run deep, and the 20+ tool call warning prevents runaway context growth.

### For enhanced summaries: **Haiku**

If you enable `SECOND_BRAIN_ENHANCE=1`, the session-stop hook uses Haiku to write structured CONTEXT.md summaries. Haiku is the cheapest model -- ~500 tokens per session end. This is the only model the second brain calls directly, and it's opt-in.

### Model routing cheat sheet

| Task | Model | Thinking |
|------|-------|----------|
| File edits, boilerplate | Sonnet | Off |
| Multi-file features, debugging, tests | Sonnet | On |
| Architecture, planning, subtle bugs | Opus | On |
| Enhanced CONTEXT.md summaries | Haiku | N/A (opt-in) |

**Rule of thumb:** If the decision will be referenced in 6 months, use Opus. Everything else, Sonnet. Toggle extended thinking per-task for complex reasoning.

---

## Best Practices

### Session hygiene

1. **Start sessions with context.** After `/clear`, paste a 2-sentence summary. The CONTEXT.md does this automatically, but you can add more:
   ```
   Continuing auth middleware rewrite. Last session: finished token refresh logic.
   Next: wire it into the API routes in src/lib/api/.
   ```

2. **Be specific in messages.** Instead of "fix it" or "yes", say "Yes, update `src/lib/auth.ts` and run `pnpm test`". The vague message guard warns you, but specificity is the real fix.

3. **Use /clear after 15-20 turns.** The CONTEXT.md reminder triggers at 20 tool calls. Don't ignore it -- session cost grows linearly with context size.

4. **Point to files, not concepts.** "@src/components/Header.tsx needs a mobile menu" beats "add a hamburger menu". Claude spends fewer tokens searching.

### Vault organization

1. **Decisions go in 01-projects/.** Every "we chose X over Y because Z" deserves a line. Future you (and future Claude) will thank you.

2. **Patterns need code, not descriptions.** "Use Zod for validation" is useless. Show the actual pattern with the actual import. See `vault-template/04-patterns/` for examples.

3. **Use tags for cross-linking.** Add `#auth #nextjs #decision` at the bottom of notes. Claude can search by tag.

4. **Process inbox weekly.** Dump everything in `00-inbox/` during the week, sort into proper folders on the weekend.

5. **Keep it honest.** Write what actually happened, not what you wish happened. "We chose the quick fix because of the deadline. Proper fix: [link]" is more useful than pretending the quick fix was the right call.

### Hook tuning

1. **Adjust the vague message threshold.** If 5 words is too aggressive, edit `hooks/user-prompt-submit.sh` line that checks `WORD_COUNT -lt 5`. Try 3 for a lighter touch.

2. **Adjust the /clear reminder threshold.** The session-stop hook triggers at 20 tool calls. Edit `hooks/session-stop.sh` line that checks `TOOL_CALL_COUNT -gt 20`. Lower it for shorter sessions, raise it if you do deep work.

3. **Don't disable the vague message guard.** The savings are invisible but real. 422 short messages burned 578M tokens in one month of real usage. Even a 50% reduction pays for itself.

### Working with the second brain across projects

- Each project gets its own CONTEXT.md at `~/.claude/projects/{project-key}/CONTEXT.md`
- Switch projects naturally -- the session-start addon loads the right context based on your working directory
- Vault queries cross project boundaries (that's the point -- patterns learned in project A help project B)

---

## Testing Guide

After installation, verify everything works. Push each component to its limits.

### Test 1: Session-stop hook writes CONTEXT.md

Simulate a session end with mock environment variables:

```bash
CLAUDE_PROJECT_DIR="$(pwd)" \
CLAUDE_SESSION_SUMMARY="Built authentication middleware. Chose Lucia over NextAuth for session control. Stopped at token refresh logic in src/lib/auth.ts." \
CLAUDE_TOOL_CALL_COUNT=25 \
bash ~/.claude/hooks/session-stop.sh
```

**Expected:** `second-brain: context snapshot written to ~/.claude/projects/.../CONTEXT.md`

Verify the output:
```bash
PROJECT_KEY=$(echo "$(pwd)" | sed 's|/|-|g' | sed 's|^-||')
cat ~/.claude/projects/${PROJECT_KEY}/CONTEXT.md
```

**Expected output:**
```markdown
# Context: your-project-name
Updated: 2026-03-30 15:00

## Last session
Built authentication middleware. Chose Lucia over NextAuth...

## Next
Continue from where you left off.

> Long session (25 tool calls). Consider /clear at start of next session.
```

### Test 2: Stub fallback (no summary available)

```bash
CLAUDE_PROJECT_DIR="$(pwd)" \
CLAUDE_SESSION_SUMMARY="" \
bash ~/.claude/hooks/session-stop.sh
```

**Expected:** `second-brain: stub written (no summary available)`

The CONTEXT.md should contain "Auto-summary unavailable. Review recent git log for context."

### Test 3: Session-start addon loads CONTEXT.md

```bash
CLAUDE_PROJECT_DIR="$(pwd)" bash ~/.claude/hooks/session-start-addon.sh
```

**Expected:** Prints the CONTEXT.md content to stdout (which Claude Code injects into the session).

### Test 4: Vague message guard

**Short message (should warn):**
```bash
CLAUDE_USER_PROMPT="yes" bash ~/.claude/hooks/user-prompt-submit.sh
```
**Expected:** Warning on stderr about short message.

**Detailed message (should pass silently):**
```bash
CLAUDE_USER_PROMPT="Update the login form validation in src/components/LoginForm.tsx" \
bash ~/.claude/hooks/user-prompt-submit.sh
```
**Expected:** No output (exit 0, no warning).

**Slash command (should be ignored):**
```bash
CLAUDE_USER_PROMPT="/commit" bash ~/.claude/hooks/user-prompt-submit.sh
```
**Expected:** No output. Slash commands are excluded from the check.

### Test 5: Edge cases

**Very long summary (stress test):**
```bash
LONG_SUMMARY=$(python3 -c "print('word ' * 500)")
CLAUDE_PROJECT_DIR="$(pwd)" \
CLAUDE_SESSION_SUMMARY="$LONG_SUMMARY" \
bash ~/.claude/hooks/session-stop.sh
```
**Expected:** Writes without error. CONTEXT.md will be large but functional.

**Special characters in project name:**
```bash
CLAUDE_PROJECT_DIR="/tmp/my project (v2) [test]" \
CLAUDE_SESSION_SUMMARY="Testing special chars" \
bash ~/.claude/hooks/session-stop.sh
```
**Expected:** Project name sanitized. No injection, no errors.

**Missing CLAUDE_PROJECT_DIR:**
```bash
unset CLAUDE_PROJECT_DIR
CLAUDE_SESSION_SUMMARY="Testing fallback" \
bash ~/.claude/hooks/session-stop.sh
```
**Expected:** Falls back to `$(pwd)`. Should still work.

### Test 6: Install/uninstall cycle

```bash
# Fresh install
./install.sh

# Verify hooks exist
ls -la ~/.claude/hooks/session-stop.sh
ls -la ~/.claude/hooks/session-start-addon.sh
ls -la ~/.claude/hooks/user-prompt-submit.sh

# Verify addon is wired
grep "baazigar-second-brain" ~/.claude/hooks/session-start.sh

# Verify vault exists
ls ~/Second-Brain/CLAUDE.md

# Uninstall
./uninstall.sh

# Verify hooks removed
ls ~/.claude/hooks/session-stop.sh 2>&1  # Should fail
ls ~/.claude/hooks/session-start-addon.sh 2>&1  # Should fail

# Verify addon line removed
grep "baazigar-second-brain" ~/.claude/hooks/session-start.sh  # Should find nothing

# Verify vault preserved (never deleted by uninstall)
ls ~/Second-Brain/CLAUDE.md  # Should still exist
```

### Test 7: Idempotent install

Run `./install.sh` twice in a row. Second run should:
- Say "session-start.sh already has addon source line" (not add a duplicate)
- Say "~/Second-Brain already exists. Skipping vault creation."
- Not break anything

### Test 8: Real Claude Code session

The real test. Start a Claude Code session in any project, do some work, then exit. Check:

```bash
# After exiting the session
PROJECT_KEY=$(echo "$(pwd)" | sed 's|/|-|g' | sed 's|^-||')
cat ~/.claude/projects/${PROJECT_KEY}/CONTEXT.md
```

Start a new session in the same project. You should see the context loaded in the session start output.

---

## Philosophy

### Kill, don't pause

The live observer fires on every tool call, maintaining a parallel session. At 460 messages and 5.6 MB per session, it burns more tokens than your actual work. Pausing it leaves the infrastructure in place, tempting re-enablement. Killing it and replacing with a single end-of-session write is fundamentally different: O(1) per session instead of O(n) per tool call.

### Three layers, not one system

A monolithic memory system that loads everything on every message makes the token problem worse. Three layers with different access patterns:

1. **Always loaded** (CONTEXT.md): ~200 tokens. The minimum Claude needs to continue your work.
2. **On-demand** (Obsidian vault): 0 tokens when not querying. Accessible only when you ask.
3. **Automatic** (behavioral hooks): 0 tokens. Shell scripts that enforce good habits.

### On-demand, not always-on

Every connected MCP server adds tool definitions to every message's context overhead. Five servers = 5x overhead on every exchange, even idle. The Obsidian MCP runs only while Obsidian is open. Close it and the overhead disappears. Pay only when you use it.

### Default works without API keys

Public tools that require API keys on install have high abandonment. The session-stop hook reads `CLAUDE_SESSION_SUMMARY` and writes it directly. No API call, no latency, no key. Enhanced mode with Haiku is opt-in for power users.

### Non-destructive installation

The installer never replaces or modifies existing files destructively:
- Hook files are deployed alongside existing ones, not as overwrites
- The session-start addon is injected via a single `source` line
- If settings.json exists, the installer warns instead of attempting a fragile JSON merge in bash
- Uninstall reverses exactly what install did. Nothing more.

### Plain markdown, no lock-in

The Obsidian vault is a folder of `.md` files. No database, no proprietary format, no sync service. If the MCP plugin is abandoned (single-maintainer project), `grep -r` is the fallback. Your knowledge outlives any tool.

### Behavioral enforcement over documentation

Documentation says "use /clear after 15 turns." Nobody reads documentation. A hook that prints a warning when your session is long actually changes behavior. The vague message guard catches waste at input time, not after 100K tokens have been burned. These hooks are non-blocking: warnings, not gates. They nudge, they don't block.

### Minimal token footprint

The goal is not zero overhead (impossible with continuity), but overhead proportional to value. A 200-token snapshot that tells Claude exactly where you left off is worth more than a 2000-token summary blob that rehashes old context.

---

## Customization

### Change the vault location

Edit `install.sh` line that sets `VAULT_DIR` and `hooks/session-start-addon.sh` if you want the vault somewhere other than `~/Second-Brain`.

### Add your own hooks

The settings.json supports any Claude Code hook event. Add your own alongside the second brain hooks:

```json
"PreToolUse": [
  {
    "matcher": "Bash",
    "hooks": [
      { "type": "command", "command": "bash ~/.claude/hooks/my-custom-hook.sh" }
    ]
  }
]
```

### Customize the CONTEXT.md format

Edit `hooks/session-stop.sh`. The `write_from_summary` function controls the default format. The `write_enhanced` function controls the Haiku-generated format.

### Integrate with existing memory systems

The second brain doesn't replace claude-mem's search index. If you use claude-mem:
1. Kill the observer (the expensive part)
2. Keep the search MCP (on-demand queries)
3. The session-start addon loads after claude-mem's injection, so both work together

---

## Troubleshooting

**CONTEXT.md not being written on session end**
- Check if Stop hook is in your settings.json: `grep "Stop" ~/.claude/settings.json`
- Check if the hook file exists: `ls -la ~/.claude/hooks/session-stop.sh`
- Test manually: `CLAUDE_PROJECT_DIR="$(pwd)" CLAUDE_SESSION_SUMMARY="test" bash ~/.claude/hooks/session-stop.sh`

**CONTEXT.md not loading on session start**
- Check if the addon source line is in session-start.sh: `grep "baazigar" ~/.claude/hooks/session-start.sh`
- Check if the addon file exists: `ls -la ~/.claude/hooks/session-start-addon.sh`
- Check if a CONTEXT.md exists for this project: `PROJECT_KEY=$(echo "$(pwd)" | sed 's|/|-|g' | sed 's|^-||') && cat ~/.claude/projects/${PROJECT_KEY}/CONTEXT.md`

**Vague message warning not appearing**
- Check if UserPromptSubmit hook is in settings.json: `grep "UserPromptSubmit" ~/.claude/settings.json`
- Test manually: `CLAUDE_USER_PROMPT="yes" bash ~/.claude/hooks/user-prompt-submit.sh`
- Note: `UserPromptSubmit` may not be available in older Claude Code versions

**Obsidian vault not queryable from Claude Code**
- Is Obsidian open with the ~/Second-Brain vault?
- Is the Claude Code MCP plugin installed and enabled in Obsidian?
- Check Claude Code: run `/mcp` and look for the obsidian server
- Fallback: ask Claude to `grep -r "your query" ~/Second-Brain/`

**install.sh says "settings.json exists but is missing hook entries"**
- This is expected. The installer won't auto-merge JSON.
- Follow [docs/manual-setup.md](docs/manual-setup.md) to add the hook entries manually.

---

## FAQ

**Does this replace claude-mem?**
No. Kill the observer (the expensive part), keep the search index. This replaces the continuous observer with a single end-of-session write.

**Do I need an API key?**
No. Default mode uses `CLAUDE_SESSION_SUMMARY` env var. Enhanced mode (optional, `SECOND_BRAIN_ENHANCE=1`) uses Haiku for richer summaries and needs an API key.

**What if the Obsidian MCP plugin breaks?**
The vault is plain markdown. Search it with grep or ask Claude to read the files directly. Zero lock-in.

**Does this work on Windows?**
Not yet. macOS and Linux only (bash hooks). Windows support (PowerShell hooks) is planned for v2.

**Can I use this with multiple machines?**
Yes. Sync your `~/Second-Brain` vault via iCloud, Dropbox, or Syncthing. CONTEXT.md files are per-machine (they live in `~/.claude/projects/`) and shouldn't be synced.

**Will this break my existing Claude Code setup?**
No. The installer is non-destructive. It adds files alongside yours, never overwrites. If something goes wrong, `./uninstall.sh` reverses everything.

**How do I measure my token savings?**
```bash
# Check CONTEXT.md sizes
wc -c ~/.claude/projects/*/CONTEXT.md

# Compare to old observer sessions
ls -lh ~/.claude/projects/*observer* 2>/dev/null

# Count vague message warnings (check your terminal output)
```

---

## Uninstall

```bash
cd baazigar-second-brain
./uninstall.sh
```

What it removes:
- `~/.claude/hooks/session-stop.sh`
- `~/.claude/hooks/user-prompt-submit.sh`
- `~/.claude/hooks/session-start-addon.sh`
- The `source` line from `~/.claude/hooks/session-start.sh`

What it preserves (your data):
- `~/Second-Brain` vault (remove manually: `rm -rf ~/Second-Brain`)
- CONTEXT.md files (remove: `find ~/.claude/projects -name CONTEXT.md -delete`)
- settings.json hook entries (remove manually per [docs/manual-setup.md](docs/manual-setup.md))

---

## License

MIT
