# Manual Setup Guide

Use this if you already have a `~/.claude/settings.json` and `install.sh` skipped the settings patch.

## Add hooks to your existing settings.json

Open `~/.claude/settings.json` and add these entries to the `"hooks"` object.

### Stop hook (writes CONTEXT.md at session end)

```json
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
```

### UserPromptSubmit hook (warns on vague messages)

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

### SessionStart addon (loads CONTEXT.md)

If you already have a `SessionStart` hook that runs `session-start.sh`, add this line at the end of your `~/.claude/hooks/session-start.sh`:

```bash
# Baazigar Second Brain: load context from last session
[ -f ~/.claude/hooks/session-start-addon.sh ] && source ~/.claude/hooks/session-start-addon.sh
```

If you don't have a SessionStart hook at all, add:

```json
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
]
```

And create `~/.claude/hooks/session-start.sh` with:

```bash
#!/bin/bash
# Baazigar Second Brain: load context from last session
[ -f ~/.claude/hooks/session-start-addon.sh ] && source ~/.claude/hooks/session-start-addon.sh
```

## Enable enhanced summaries (optional)

Set this environment variable to use Haiku for richer CONTEXT.md summaries. Requires a Claude API key.

```bash
export SECOND_BRAIN_ENHANCE=1
```

Add to your `~/.zshrc` or `~/.bashrc` to make it permanent.

## Uninstall

Run `./uninstall.sh` from the repo, or manually:

1. Remove hook files:
   ```bash
   rm ~/.claude/hooks/session-stop.sh
   rm ~/.claude/hooks/user-prompt-submit.sh
   rm ~/.claude/hooks/session-start-addon.sh
   ```

2. Remove the `source` line from `~/.claude/hooks/session-start.sh`

3. Remove `Stop` and `UserPromptSubmit` entries from `~/.claude/settings.json`
