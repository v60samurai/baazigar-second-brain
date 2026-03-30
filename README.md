# Baazigar Second Brain for Claude Code

Token-efficient, cross-session memory system for Claude Code. Three layers: session snapshots, on-demand knowledge vault, and behavioral enforcement hooks.

## The Problem

Claude Code re-reads entire conversation history on every message. 99.7% of tokens are context re-reads, not output. Three root causes:

1. **Live observer burn** -- claude-mem observer hits context limit multiple times per session (5.6 MB, 460 messages). Each restart re-loads a growing summary blob.
2. **Long conversations** -- sessions grow 6.2x more expensive without `/clear` discipline.
3. **Vague messages** -- short messages burn 578M tokens/month as Claude loops trying to figure out intent.

## The Solution

Three layers, each solving one problem:

```
Layer 1: Session Snapshots (always loaded, ~200 tokens)
  CONTEXT.md written at session end, loaded at session start.
  Replaces the 5.6 MB observer with a 200-token snapshot.

Layer 2: Obsidian Vault (on-demand, 0 tokens idle)
  Personal knowledge queryable via MCP only when you ask.
  Zero idle cost -- no tools registered when Obsidian is closed.

Layer 3: Behavioral Hooks (automatic enforcement)
  Vague message warnings. /clear reminders. No discipline required.
```

## Results

| Metric | Before | After | Savings |
|--------|--------|-------|---------|
| Session start tokens | ~2000 | ~200 | 90% |
| Observer session size | 5.6 MB | 0 | 100% |
| Idle MCP cost | continuous | 0 | 100% |
| Vague message waste | 578M tokens/mo | reduced | ~80% |

## Quick Start

```bash
git clone https://github.com/v60samurai/baazigar-second-brain.git
cd baazigar-second-brain
./install.sh
```

The installer:
1. Deploys three hook scripts to `~/.claude/hooks/`
2. Wires hooks into `~/.claude/settings.json` (or warns if it exists)
3. Creates `~/Second-Brain` Obsidian vault from template

**If you have an existing settings.json**, the installer won't modify it. See [docs/manual-setup.md](docs/manual-setup.md) for the exact JSON to add.

## Post-Install Steps (Manual)

1. **Restart Claude Code** to load the new hooks
2. **Install Obsidian** from [obsidian.md](https://obsidian.md) (free)
3. Open `~/Second-Brain` as vault in Obsidian
4. Install **Claude Code MCP** plugin in Obsidian (by iansinnott)
5. Enable **AutoDream** in Claude Code: run `/memory` and toggle it ON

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
```

Next session, `session-start-addon.sh` loads this into context. ~200 tokens instead of ~2000.

**Enhanced mode (optional):** Set `SECOND_BRAIN_ENHANCE=1` to use Haiku for structured summaries. Requires a Claude API key. Default mode needs no API key.

### Layer 2: Obsidian Vault

Your `~/Second-Brain` vault is plain markdown, organized for Claude queries:

```
~/Second-Brain/
  00-inbox/          Quick captures
  01-projects/       Per-project decisions, architecture, retros
  02-pm/             PM frameworks, career docs
  03-research/       Deep research by topic
  04-patterns/       Code patterns that worked
  05-daily/          Optional daily notes
```

Open Obsidian to make the vault queryable via MCP. Close it when done. Zero idle cost.

**Fallback:** The vault is plain `.md` files. If the MCP plugin breaks, `grep -r "query" ~/Second-Brain/` works as a zero-dependency fallback.

### Layer 3: Behavioral Hooks

- **Vague message guard** (`user-prompt-submit.sh`): warns when messages are under 5 words. Non-blocking.
- **/clear reminder**: CONTEXT.md includes a reminder when sessions exceed 20 tool calls.
- **AutoDream**: native Claude Code feature that consolidates MEMORY.md every 24h.

## File Structure

```
baazigar-second-brain/
  install.sh                  One-command setup
  uninstall.sh                Clean removal
  hooks/
    session-stop.sh           Writes CONTEXT.md at session end
    session-start-addon.sh    Loads CONTEXT.md at session start
    user-prompt-submit.sh     Vague message warning
  vault-template/             Obsidian vault starter
    CLAUDE.md                 Vault conventions for Claude
    04-patterns/              Starter code patterns
  claude-config/
    settings-hooks-only.json  Settings template (hooks only)
    CLAUDE.md                 Global CLAUDE.md template
  docs/
    manual-setup.md           Manual settings.json instructions
  examples/
    CONTEXT.md                Example session snapshot
    vault-query.md            Example vault query conversation
    token-savings.md          Before/after token comparison
  PHILOSOPHY.md               Why this architecture
```

## Uninstall

```bash
cd baazigar-second-brain
./uninstall.sh
```

Removes hooks and cleans session-start.sh. Your vault and CONTEXT.md files are preserved (remove manually if desired).

## FAQ

**Does this replace claude-mem?**
No. Kill the observer (the expensive part), keep the search index. This system replaces the continuous observer with a single end-of-session write.

**Do I need an API key?**
No. Default mode uses the `CLAUDE_SESSION_SUMMARY` env var that Claude Code sets. Enhanced mode (optional) uses Haiku for richer summaries.

**What if the Obsidian MCP plugin breaks?**
The vault is plain markdown. Search it directly with grep or ask Claude to read the files. No lock-in.

**Does this work on Windows?**
Not yet. macOS and Linux only. Windows support is planned.

## License

MIT
