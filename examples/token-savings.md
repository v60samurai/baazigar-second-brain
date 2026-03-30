# Token Savings: Before vs After

## Before (live observer)

```
Session start:
  Observer summary blob:    ~2000 tokens (loaded every message)
  Observer session file:    5.6 MB per session (460 messages)
  Observer tool calls:      fires on every tool call
  Idle cost:                continuous (even when not querying memory)

Typical session (30 turns):
  Context re-reads:         2000 tokens x 30 = 60,000 tokens just for observer
  Plus your actual work:    varies
```

## After (second brain)

```
Session start:
  CONTEXT.md snapshot:      ~150-200 tokens (loaded once)
  Obsidian vault:           0 tokens idle (on-demand only)
  Behavioral hooks:         0 tokens (run as shell scripts)

Typical session (30 turns):
  Context re-reads:         200 tokens x 30 = 6,000 tokens for context
  Vault queries:            only when you ask (500-1000 tokens per query)
```

## The math

| Metric                    | Before         | After          | Savings |
|---------------------------|----------------|----------------|---------|
| Session start tokens      | ~2000          | ~200           | 90%     |
| Per-message overhead      | ~2000 tokens   | ~200 tokens    | 90%     |
| Observer session size     | 5.6 MB         | 0              | 100%    |
| Idle MCP cost             | continuous     | 0              | 100%    |
| Vague message waste       | 578M tokens/mo | reduced by 80% | ~80%    |

## How to measure your own savings

1. Check CONTEXT.md size: `wc -c ~/.claude/projects/*/CONTEXT.md`
2. Compare to your old observer sessions: `ls -lh ~/.claude/projects/*observer*`
3. Monitor vague message warnings in stderr output
