# Second Brain for Claude Code — Design Spec

**Date:** 2026-03-30
**Author:** Harshit Badiger (Baazigar)
**Goal:** Token-efficient, cross-session memory system for Claude Code — public repo, replicable by anyone.

---

## Problem Statement

Claude Code re-reads entire conversation history on every message. 99.7% of tokens are context re-reads, not output. Three root causes:

1. **Live observer burn** — claude-mem observer agent hits context limit multiple times per night (5.6MB, 460 messages, 21 real user messages). Each restart re-loads a growing summary blob.
2. **Long conversations** — 87 sessions grew 6.2x more expensive by the end. No `/clear` discipline.
3. **Vague messages** — 422 short messages burned 578M tokens as Claude looped trying to figure out intent.

A "second brain" that adds more context to load makes problems 1+2 worse unless it's **surgical** — load only what's relevant, only when needed.

---

## Design Goals

1. **Session start < 500 tokens of injected context** (vs current ~2000+ from observer summaries)
2. **Project continuity** — Claude always knows: what we're building, last decision, where we stopped
3. **Personal knowledge queryable on demand** — PM docs, career notes, research — not auto-loaded
4. **Behavioral enforcement** — system prevents the vague message and long-conversation problems automatically
5. **Public, replicable** — anyone on macOS/Linux can clone and set up in < 30 minutes

---

## Architecture: Three Layers

```
┌─────────────────────────────────────────────────────────────┐
│  LAYER 1: Session Snapshots (always loaded, ~200 tokens)    │
│  ~/.claude/projects/*/CONTEXT.md                            │
│  Written by Stop hook, read by SessionStart hook            │
├─────────────────────────────────────────────────────────────┤
│  LAYER 2: Obsidian Vault (on-demand query, 0 tokens idle)   │
│  ~/Second-Brain/ vault                                       │
│  MCP server: iansinnott/obsidian-claude-code-mcp            │
│  Connect → query → disconnect                                │
├─────────────────────────────────────────────────────────────┤
│  LAYER 3: Behavioral Hooks (automatic enforcement)          │
│  PreToolUse: warn on vague messages                          │
│  Stop: write CONTEXT.md snapshot                            │
│  AutoDream: consolidate MEMORY.md every 24h                 │
└─────────────────────────────────────────────────────────────┘
```

---

## Layer 1: Session Snapshots

### What
A `CONTEXT.md` file per project, written at session end by a Stop hook. Max 200 tokens. Loaded via `SessionStart` hook alongside existing claude-mem injection.

### CONTEXT.md format
```markdown
# Context: [project-name]
Updated: 2026-03-30 22:31

## What we're building
[1 sentence]

## Last session
- Built: [what was completed]
- Decision: [key architectural choice made]
- Stopped at: [exact task/file/state]

## Next
[1-2 sentences on what comes next]
```

### Stop hook behavior
1. Fires when Claude Code session ends
2. Calls Haiku (`claude -p --model haiku`) with the last session's tool calls summary
3. Writes 5-bullet CONTEXT.md to `~/.claude/projects/{project}/CONTEXT.md`
4. Cost: ~500 tokens (Haiku) per session end — negligible

### Why not the live observer?
The live observer fires on every tool call, maintaining a running session in parallel. Each event message re-reads the full observer conversation. At 460 messages/session (5.6MB), it's burning more than the primary session. The Stop hook fires once, writes once, costs almost nothing. `/clear` reminder fires when tool_calls > 20 (long session proxy), not a hard 15-turn counter.

---

## Layer 2: Obsidian Vault (COG-inspired)

### What
Local Obsidian vault at `~/Second-Brain/` with structure optimized for Claude Code queries. Accessible via `iansinnott/obsidian-claude-code-mcp` plugin — WebSocket MCP server embedded in Obsidian.

### Vault Structure
```
~/Second-Brain/
├── CLAUDE.md                    # Vault conventions for Claude
├── 00-inbox/                    # Quick capture, unsorted
├── 01-projects/                 # Per-project decision logs
│   └── {project-name}/
│       ├── decisions.md         # Why we chose X over Y
│       ├── architecture.md      # System diagram, data flows
│       └── retrospective.md     # What broke, what we learned
├── 02-pm/                       # PM frameworks, job search, career
│   ├── frameworks/
│   ├── companies/
│   └── career/
├── 03-research/                 # Deep research notes by topic
├── 04-patterns/                 # Code patterns that worked
│   ├── frontend.md
│   ├── backend.md
│   └── agent-prompts.md
└── 05-daily/                    # Optional daily notes
```

### MCP setup (on-demand only)
- MCP server runs only while Obsidian is open
- NOT added to global `~/.claude/settings.json` permanently
- Usage pattern: "Open Obsidian → plugin auto-registers on WebSocket port 22360 → Claude Code connects → close Obsidian when done"
- Claude Code auto-discovers the server via WebSocket. No manual `/mcp add` needed while Obsidian is open.
- **Fallback if plugin abandoned:** the vault is plain markdown files at `~/Second-Brain/`. A simple `grep -r "query" ~/Second-Brain/` works as a zero-dependency fallback. Document this in README.

### Obsidian MCP Risk
`iansinnott/obsidian-claude-code-mcp` is a single-maintainer project. The vault itself (plain `.md` files) has no lock-in. If the plugin breaks, fallback is direct file search. README must document this.

### Why on-demand?
Each connected MCP server adds its tool definitions to every message's context overhead. 5 servers = 5x overhead on every exchange, even when not querying. On-demand = zero idle cost.

---

## Layer 3: Behavioral Hooks

### Stop hook → CONTEXT.md writer
Writes session snapshot (see Layer 1).

### AutoDream
Native Claude Code feature. Toggle on via `/memory` menu. Runs background sub-agent every 24h after 5+ sessions to consolidate MEMORY.md files — deduplicates, removes stale entries, converts relative dates to absolute, keeps MEMORY.md under 200 lines.

### UserPromptSubmit → vague message guard (optional, opt-in)
Shell script that counts words in user message. Fires on `UserPromptSubmit` event (receives `CLAUDE_USER_PROMPT` env var), not `PreToolUse` (which only receives tool name/input). If < 5 words AND not a slash command, prints a warning to stderr:
```
⚠️  Short message detected. Be specific to save tokens.
Instead of "yes" → "Yes, update login page and run tests"
```
Non-blocking — just a warning. User can ignore.

> **Note:** Verify `UserPromptSubmit` event availability in your Claude Code version before implementing. If unavailable, cut this hook from v1.

### /clear reminder (informational only)
The Stop hook appends a `/clear` reminder to CONTEXT.md when session was long. No turn counter needed — the Stop hook can check the session's tool call count as a proxy for session length. If tool_calls > 20, add the reminder line.

---

## What Gets Killed / Changed

| Current | Replacement | Reason |
|---------|-------------|--------|
| claude-mem live observer | Stop hook CONTEXT.md writer | Observer burns 5.6MB/session; hook costs ~500 tokens once |
| No /clear discipline | CONTEXT.md reminder after 15 turns | Automates the behavior change |
| Vague messages | UserPromptSubmit warning hook | Catches at input, not after damage done |
| Manual memory indexing | AutoDream (native) | Zero-cost native consolidation |

---

## Public Repo Structure

```
baazigar-second-brain/
├── README.md                    # Setup guide (< 30 min)
├── PHILOSOPHY.md                # Why this architecture
├── install.sh                   # One-command setup script
├── hooks/
│   ├── session-start.sh         # Existing hook (enhanced)
│   ├── session-stop.sh          # NEW: writes CONTEXT.md
│   └── pre-tool-use.sh          # NEW: vague message guard
├── vault-template/              # Obsidian vault starter
│   ├── CLAUDE.md
│   ├── 00-inbox/.gitkeep
│   ├── 01-projects/.gitkeep
│   ├── 02-pm/.gitkeep
│   ├── 03-research/.gitkeep
│   ├── 04-patterns/
│   │   ├── frontend.md          # Starter patterns
│   │   └── backend.md
│   └── 05-daily/.gitkeep
├── claude-config/
│   ├── CLAUDE.md                # Global CLAUDE.md template
│   └── settings.json.template   # Settings with hooks wired
└── docs/
    └── token-savings.md         # How to measure your savings
```

---

## Success Metrics

| Metric | Baseline | Target |
|--------|----------|--------|
| Session start tokens | ~2000 (observer summary) | < 500 (CONTEXT.md) |
| Observer session size | 5.6MB / session | 0 (observer killed) |
| Turns before /clear | 80+ (no discipline) | 15 (enforced) |
| Vague messages | 422 / month | < 50 / month |
| Setup time (new user) | — | < 30 min |

---

## Non-Goals

- Real-time sync between devices (use iCloud/Dropbox for Obsidian vault)
- Automatic Obsidian queries (always manual/on-demand)
- Replacing claude-mem MCP entirely (keep the search index, kill the observer)
- Windows support in v1 (macOS/Linux only; Windows is v2)
