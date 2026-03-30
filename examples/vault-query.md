# Example: Querying Your Obsidian Vault from Claude Code

## Setup
1. Open Obsidian with your ~/Second-Brain vault
2. The Claude Code MCP plugin auto-registers on port 22360

## Example conversation

```
You: What patterns do I have for form validation?

Claude: Searching your vault for "form validation"...

Found in 04-patterns/frontend.md:

  ## Form pattern (React Hook Form + Zod)
  When to use: any form with validation.
  Rule: Zod schema is the source of truth. Infer TypeScript types from it.

You: What did we decide about auth in the dashboard project?

Claude: Searching your vault for "auth" in "01-projects/dashboard"...

Found in 01-projects/dashboard/decisions.md:

  ## Auth approach (2026-03-15)
  We chose Lucia + Arctic over NextAuth because:
  - Full control over session storage (PostgreSQL, not JWT)
  - Arctic handles OAuth providers without the NextAuth abstraction layer
  Trade-off: more setup code, but no magic. We own the session table.
```

## Fallback (if Obsidian MCP plugin unavailable)

The vault is plain markdown. You can always search directly:

```
You: Search my second brain for auth decisions

Claude: Let me search ~/Second-Brain directly.
*uses grep/glob to search markdown files*
```
