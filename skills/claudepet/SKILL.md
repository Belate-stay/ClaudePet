---
name: claudepet
description: Drive the ClaudePet Windows desktop companion (启动/停止/状态/让它用气泡说话) from Claude Code. Use when the user mentions ClaudePet, 桌宠, desktop pet, or wants a message shown in the pet bubble.
---

# ClaudePet

ClaudePet is a Windows 10/11 desktop companion (WPF desktop pet + speech bubble + tray + optional voice) backed by Claude Code CLI.
The plugin bundles the full runtime under `${CLAUDE_PLUGIN_ROOT}\runtime` and one launcher: `${CLAUDE_PLUGIN_ROOT}\scripts\claudepet.ps1`.

## Commands

Always invoke the bundled launcher through Windows PowerShell:

```powershell
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" start     # default when no command given; add --no-backend to skip the Claude backend
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" stop
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" status
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" say "文本"
& "$env:CLAUDE_PLUGIN_ROOT\scripts\claudepet.ps1" doctor
```

If `CLAUDE_PLUGIN_ROOT` is not set, locate the plugin root as the folder containing `.claude-plugin\plugin.json`.
When the user has installed the CLI via npm / pip / Release, plain `claudepet <command>` is equivalent.

## Notes

- The launcher syncs the runtime scripts and bundled font into `%LOCALAPPDATA%\ClaudePet` (or `$env:CLAUDEPET_HOME`) and never overwrites user state files such as `config.json`, `pet_state.json` or logs.
- The pet runs hidden (tray mode). Its window, bubble and settings are driven by the user; do not try to automate GUI clicks.
- Runtime state / IPC files live in the app home folder: `config.json` (settings incl. `workDir`, `watchMode`, `model`, `effort`), `bubble.txt` (last reply bubble), `inbox.txt` (messages sent to the backend), `telemetry.json` (context/balance), `backend.json` (backend pid/session), `pet_state.json` (mood/hunger/time currency), `agents.json` (background agents).
- The backend spawns the `claude` CLI found on PATH (or common npm/native install locations). `doctor` reports whether Claude Code, ffmpeg, PowerShell 5.1 and speech features are available.
- Only Windows 10/11 is supported. Do not attempt to start it on macOS/Linux.
