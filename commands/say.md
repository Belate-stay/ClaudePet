---
description: Make the ClaudePet desktop bubble display a short message
argument-hint: "<text>"
allowed-tools: Bash(powershell.exe:*)
---

Make the ClaudePet desktop pet show this message in its speech bubble: $ARGUMENTS

Run:

```powershell
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" say "$ARGUMENTS"
```

If `$env:CLAUDE_PLUGIN_ROOT` is empty in your shell, use the directory that contains `.claude-plugin\plugin.json` of this plugin instead.
If the pet is not running, tell the user they can start it with `/claudepet:start`.
