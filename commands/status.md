---
description: Show ClaudePet running state, backend session, context usage and balance
allowed-tools: Bash(powershell.exe:*)
---

Show the current ClaudePet status:

```powershell
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" status
```

If `$env:CLAUDE_PLUGIN_ROOT` is empty in your shell, use the directory that contains `.claude-plugin\plugin.json` of this plugin instead.
Summarize the output for the user in one or two lines.
