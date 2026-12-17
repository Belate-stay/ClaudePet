---
description: Stop the ClaudePet desktop companion gracefully
allowed-tools: Bash(powershell.exe:*)
---

Stop ClaudePet (pet UI, backend worker and voice service):

```powershell
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" stop
```

If `$env:CLAUDE_PLUGIN_ROOT` is empty in your shell, use the directory that contains `.claude-plugin\plugin.json` of this plugin instead.
Report the result briefly.
