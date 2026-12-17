param(
  [switch]$NoBackend
)

$lv = $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)
$lvRe = [regex]::Escape($lv)
$procRe = "(live-view|ClaudePet|$lvRe)\\(bubble|run-backend|voice-service|agent-worker)\.ps1"
$bubbleRe = "(live-view|ClaudePet|$lvRe)\\bubble\.ps1"

# 1. Stop previous bubble.ps1, voice-service.ps1, agent-worker.ps1 and run-backend.ps1 process trees cleanly
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
  Where-Object { $_.CommandLine -match $procRe } |
  ForEach-Object {
    $targetPid = $_.ProcessId
    if ($_.CommandLine -match '(run-backend|agent-worker)\.ps1') {
      & taskkill /PID $targetPid /T /F 2>$null | Out-Null
    } else {
      Stop-Process -Id $targetPid -Force -ErrorAction SilentlyContinue
    }
  }
Start-Sleep -Milliseconds 300

# 2. Reset IPC files
[IO.File]::WriteAllText((Join-Path $lv 'bubble.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'status.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'ui_cmd.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'voice_cmd.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'voice_state.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'sys_audio.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'inbox.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'inbox.pos'), '0', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'agents.json'), '[]', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'agent_events.txt'), '', $utf8)
[IO.File]::WriteAllText((Join-Path $lv 'agent_events.pos'), '0', $utf8)
Remove-Item (Join-Path $lv 'paused.flag') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $lv 'typing.ts')   -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $lv 'speaking.ts') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $lv 'backend.json') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $lv 'prev_frame.jpg') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $lv 'prev_win.txt') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $lv 'last_spoke.ts') -Force -ErrorAction SilentlyContinue

# 3. Read backendMode from config.json (default = 'tray')
$backendMode = 'tray'
$cfgWorkDir = ''
$cfgPath = Join-Path $lv 'config.json'
if (Test-Path $cfgPath) {
  try {
    $j = [IO.File]::ReadAllText($cfgPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    if ($j.backendMode -in @('tray', 'window')) { $backendMode = [string]$j.backendMode }
    if ($j.workDir) { $cfgWorkDir = [string]$j.workDir }
  } catch {}
}

# 4. Launch bubble.ps1 hidden (provides Desktop Pet + System Tray Icon)
$bubbleScript = Join-Path $lv 'bubble.ps1'
Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', "`"$bubbleScript`"") `
  -RedirectStandardOutput (Join-Path $lv 'bubble.out.log') `
  -RedirectStandardError  (Join-Path $lv 'bubble.err.log')

# 4b. Launch native Windows voice-service.ps1 hidden (TTS + Mic PTT + System Loopback STT)
$voiceScript = Join-Path $lv 'voice-service.ps1'
if (Test-Path $voiceScript) {
  Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$voiceScript`"")
}

# 5. Launch Claude Code backend inside dedicated conhost.exe (real TTY, hidden in tray mode or visible in window mode!)
if (-not $NoBackend) {
  $backendScript = Join-Path $lv 'run-backend.ps1'
  $wd = $cfgWorkDir
  if (-not $wd -or (-not (Test-Path -LiteralPath $wd -PathType Container))) {
    $wd = ''
    try { $wd = [Environment]::GetFolderPath('Desktop') } catch {}
    if (-not $wd -or (-not (Test-Path -LiteralPath $wd -PathType Container))) { $wd = $env:USERPROFILE }
  }
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = 'conhost.exe'
  $psi.Arguments = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$backendScript`" -WorkDir `"$($wd.Replace('"',''))`""
  $psi.WorkingDirectory = $wd
  $psi.UseShellExecute = $true
  $psi.WindowStyle = if ($backendMode -eq 'window') {
    [System.Diagnostics.ProcessWindowStyle]::Normal
  } else {
    [System.Diagnostics.ProcessWindowStyle]::Hidden
  }
  [void][System.Diagnostics.Process]::Start($psi)
}

Start-Sleep -Milliseconds 1000
(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match $bubbleRe } | Measure-Object).Count
