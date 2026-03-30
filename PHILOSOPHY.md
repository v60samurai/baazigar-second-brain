# Philosophy: Why This Architecture

## Kill, don't pause

The live observer fires on every tool call, maintaining a parallel session. At 460 messages and 5.6 MB per session, it burns more tokens than your actual work. Pausing it leaves the infrastructure in place, tempting re-enablement. Killing it and replacing with a single end-of-session write makes the cost model fundamentally different: O(1) per session instead of O(n) per tool call.

## Three layers, not one system

A monolithic memory system that loads everything on every message makes the token problem worse. Three independent layers with different access patterns:

1. **Always loaded** (CONTEXT.md): ~200 tokens. The minimum Claude needs to continue your work.
2. **On-demand** (Obsidian vault): 0 tokens when not querying. Your full knowledge base, accessible only when you ask.
3. **Automatic** (behavioral hooks): 0 tokens. Shell scripts that enforce good habits without loading context.

Each layer can fail independently. If Obsidian is closed, layers 1 and 3 still work. If the Stop hook fails, the stub fallback writes a minimal snapshot.

## On-demand, not always-on

Every connected MCP server adds tool definitions to every message's context. Five servers means 5x overhead on every exchange, even when idle. The Obsidian MCP runs only while Obsidian is open. Close it and the overhead disappears. This is the same principle as the observer replacement: pay only when you use it.

## Default works without API keys

The session-stop hook reads `CLAUDE_SESSION_SUMMARY` (set by Claude Code) and writes it directly. No API call, no latency, no key required. Enhanced mode with Haiku is opt-in for users who want structured summaries and have API access. Public tools that require API keys on install have high abandonment.

## Non-destructive installation

The installer never replaces or modifies existing files in destructive ways:

- Hooks are deployed as new files, not overwrites
- The session-start addon is injected via a `source` line, not by replacing the file
- If settings.json exists, the installer warns and points to manual instructions instead of attempting a JSON merge in bash
- Uninstall reverses exactly what install did

## Plain markdown, no lock-in

The Obsidian vault is a folder of `.md` files. No database, no proprietary format, no sync service required. If the MCP plugin is abandoned (single-maintainer risk), `grep -r` is the fallback. Your knowledge outlives any tool.

## Behavioral enforcement over documentation

Documentation says "use /clear after 15 turns." Nobody reads it. A hook that prints a warning when your session is long actually changes behavior. The vague message guard catches the problem at input time, not after 100K tokens have been burned. These hooks are non-blocking: warnings, not gates. They inform, they don't prevent.

## Minimal token footprint

The entire system adds ~200 tokens to session start. Compare to the observer's ~2000 tokens loaded on every message. The goal is not zero overhead (impossible with continuity), but overhead proportional to value: a 200-token snapshot that tells Claude exactly where you left off is worth more than a 2000-token summary blob that rehashes old context.
