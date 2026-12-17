---
description: Start the ClaudePet desktop companion (Windows)
argument-hint: "[--no-backend]"
allowed-tools: Bash(powershell.exe:*)
---

Start ClaudePet with the launcher bundled in this plugin:

```powershell
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" start $ARGUMENTS
```

If `$env:CLAUDE_PLUGIN_ROOT` is empty in your shell, use the directory that contains `.claude-plugin\plugin.json` of this plugin instead.
The launcher syncs the runtime to `%LOCALAPPDATA%\ClaudePet` and starts the pet, voice service and Claude backend hidden (tray mode).
After running it, briefly report whether it started and show the main window state. The user can also run `claudepet status` later.
