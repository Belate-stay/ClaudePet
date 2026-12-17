param(
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$RawArgs = @()
)

$ErrorActionPreference = 'Stop'
$script:CliVersion = '0.23.2'
$script:CliDir     = $PSScriptRoot
$script:PkgRoot    = Split-Path $PSScriptRoot -Parent
$script:AppHome    = if ($env:CLAUDEPET_HOME) { [IO.Path]::GetFullPath($env:CLAUDEPET_HOME) } else { Join-Path $env:LOCALAPPDATA 'ClaudePet' }
$script:RuntimeFiles = @('bubble.ps1', 'run-backend.ps1', 'capture.ps1', 'agent-worker.ps1', 'voice-service.ps1', 'start-bubble.ps1', 'launch-silent.vbs')
$script:FontFiles    = @('fonts\LXGWWenKaiGBLite-Regular.ttf', 'fonts\OFL.txt')
$script:utf8NoBom    = New-Object System.Text.UTF8Encoding($false)

function Write-Cli([string]$m) { Write-Host "[claudepet] $m" }

function Get-SourceRuntime {
  if ($env:CLAUDEPET_RUNTIME_DIR -and (Test-Path -LiteralPath (Join-Path $env:CLAUDEPET_RUNTIME_DIR 'start-bubble.ps1'))) {
    return [IO.Path]::GetFullPath($env:CLAUDEPET_RUNTIME_DIR)
  }
  $cand = Join-Path $script:PkgRoot 'runtime'
  if (Test-Path -LiteralPath (Join-Path $cand 'start-bubble.ps1')) { return $cand }
  if (Test-Path -LiteralPath (Join-Path $script:PkgRoot 'start-bubble.ps1')) { return $script:PkgRoot }
  throw "ClaudePet runtime not found under $($script:PkgRoot)"
}

function Copy-IfChanged([string]$src, [string]$dst) {
  if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { return $false }
  $same = $false
  if (Test-Path -LiteralPath $dst -PathType Leaf) {
    try {
      $a = (Get-Item -LiteralPath $src).Length; $b = (Get-Item -LiteralPath $dst).Length
      if ($a -eq $b) { $same = ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash) }
    } catch {}
  }
  if ($same) { return $false }
  $parent = Split-Path $dst -Parent
  if ($parent -and (-not (Test-Path -LiteralPath $parent))) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
  Copy-Item -LiteralPath $src -Destination $dst -Force
  try { Unblock-File -LiteralPath $dst -ErrorAction SilentlyContinue } catch {}
  return $true
}

function Ensure-Home {
  $src = Get-SourceRuntime
  $homeFull = [IO.Path]::GetFullPath($script:AppHome).TrimEnd('\')
  $srcFull  = [IO.Path]::GetFullPath($src).TrimEnd('\')
  if (-not (Test-Path -LiteralPath $homeFull)) { New-Item -ItemType Directory -Force -Path $homeFull | Out-Null }
  $updated = 0
  if ($srcFull -ne $homeFull) {
    foreach ($f in $script:RuntimeFiles) {
      if (Copy-IfChanged (Join-Path $srcFull $f) (Join-Path $homeFull $f)) { $updated++ }
    }
    foreach ($f in $script:FontFiles) {
      if (Copy-IfChanged (Join-Path $srcFull $f) (Join-Path $homeFull $f)) { $updated++ }
    }
    foreach ($b in @('claudepet.ps1', 'claudepet.cmd')) {
      $bp = Join-Path $script:CliDir $b
      if (Test-Path -LiteralPath $bp) { if (Copy-IfChanged $bp (Join-Path $homeFull (Join-Path 'bin' $b))) { $updated++ } }
    }
  }
  if ($updated -gt 0) { Write-Cli "runtime synced to $homeFull ($updated files)" }
  return $homeFull
}

function Get-PetProcs {
  $homeRe = [regex]::Escape($script:AppHome.TrimEnd('\'))
  $out = @()
  try {
    $out = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object {
      $_.CommandLine -and ($_.CommandLine -match '(bubble|run-backend|voice-service|agent-worker)\.ps1') -and ($_.CommandLine -match $homeRe)
    })
  } catch {}
  return $out
}

function Start-Pet([bool]$noBackend) {
  $h = Ensure-Home
  $sb = Join-Path $h 'start-bubble.ps1'
  if (-not (Test-Path -LiteralPath $sb)) { throw "start-bubble.ps1 missing in $h" }
  $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', $sb)
  if ($noBackend) { $a += '-NoBackend' }
  & $ps @a | Out-Null
  Write-Cli "started (home: $h)"
}

function Stop-Pet {
  $procs = @(Get-PetProcs)
  if ($procs.Count -eq 0) { Write-Cli 'not running'; return }
  $bubble = @($procs | Where-Object { $_.CommandLine -match 'bubble\.ps1' })
  if ($bubble.Count -gt 0 -and (Test-Path -LiteralPath $script:AppHome)) {
    try {
      [IO.File]::WriteAllText((Join-Path $script:AppHome 'ui_cmd.txt'), "$([DateTime]::UtcNow.Ticks)|quit", $script:utf8NoBom)
    } catch {}
    for ($i = 0; $i -lt 25; $i++) {
      Start-Sleep -Milliseconds 200
      if (@(Get-PetProcs).Count -eq 0) { break }
    }
  }
  $left = @(Get-PetProcs)
  if ($left.Count -gt 0) {
    foreach ($p in $left) {
      try {
        if ($p.CommandLine -match '(run-backend|agent-worker)\.ps1') { & taskkill /PID ([int]$p.ProcessId) /T /F 2>$null | Out-Null }
        else { Stop-Process -Id ([int]$p.ProcessId) -Force -ErrorAction SilentlyContinue }
      } catch {}
    }
    Write-Cli 'stopped (forced)'
  } else {
    Write-Cli 'stopped'
  }
}

function Send-Say([string[]]$words) {
  $text = ($words -join ' ').Trim()
  if (-not $text) { Write-Host 'Usage: claudepet say <text>'; return 1 }
  $h = Ensure-Home
  [IO.File]::WriteAllText((Join-Path $h 'bubble.txt'), $text, $script:utf8NoBom)
  [IO.File]::WriteAllText((Join-Path $h 'last_spoke.ts'), '1', $script:utf8NoBom)
  Write-Cli 'bubble sent'
  return 0
}

function Read-JsonFile([string]$path) {
  if (-not (Test-Path -LiteralPath $path)) { return $null }
  try { $raw = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8); if ($raw) { return ($raw | ConvertFrom-Json) } } catch {}
  return $null
}

function Show-Status {
  $h = $script:AppHome
  Write-Host "home:      $h"
  $procs = @(Get-PetProcs)
  $names = @()
  foreach ($n in @('bubble', 'run-backend', 'voice-service', 'agent-worker')) {
    $hit = @($procs | Where-Object { $_.CommandLine -match ("$n\.ps1") })
    if ($hit.Count -gt 0) { $names += "$n(pid $($hit[0].ProcessId))" }
  }
  if ($names.Count -gt 0) { Write-Host ("running:   " + ($names -join ', ')) } else { Write-Host 'running:   (none)' }
  $meta = Read-JsonFile (Join-Path $h 'backend.json')
  if ($null -ne $meta) {
    $sid = if ($meta.sessionId) { ([string]$meta.sessionId).Substring(0, 8) } else { '-' }
    Write-Host "backend:   pid=$($meta.pid) hwnd=$($meta.hwnd) session=$sid model=$(if ($meta.model) { $meta.model } else { 'default' }) effort=$(if ($meta.effort) { $meta.effort } else { 'default' })"
  }
  $tel = Read-JsonFile (Join-Path $h 'telemetry.json')
  if ($null -ne $tel) {
    Write-Host "telemetry: model=$($tel.model) context=$($tel.contextShort) ($($tel.contextPct)%) balance=$($tel.balanceText) turns=$($tel.turns)"
  }
  $st = Read-JsonFile (Join-Path $h 'pet_state.json')
  if ($null -ne $st) {
    Write-Host "pet:       mood=$($st.mood) hunger=$($st.hunger) timeBalanceMin=$([int]([double]$st.timeBalanceSec / 60)) unlocked=$(@($st.unlockedOutfits).Count)"
  }
  $bub = Join-Path $h 'bubble.txt'
  if (Test-Path -LiteralPath $bub) {
    $last = ([IO.File]::ReadAllText($bub, [Text.Encoding]::UTF8)).Trim()
    if ($last) {
      if ($last.Length -gt 80) { $last = $last.Substring(0, 80) + '...' }
      Write-Host "lastBubble: $last"
    }
  }
}

function Find-ClaudeExe {
  $cands = New-Object System.Collections.ArrayList
  $cmd = Get-Command claude -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source) {
    $src = [string]$cmd.Source
    if ($src -match '\.exe$' -and (Test-Path -LiteralPath $src -PathType Leaf)) { return $src }
    $dir = Split-Path $src -Parent
    if ($dir) { [void]$cands.Add((Join-Path $dir 'node_modules\@anthropic-ai\claude-code\bin\claude.exe')) }
  }
  if ($env:APPDATA)      { [void]$cands.Add((Join-Path $env:APPDATA 'npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe')) }
  if ($env:USERPROFILE)  { [void]$cands.Add((Join-Path $env:USERPROFILE '.local\bin\claude.exe')) }
  if ($env:USERPROFILE)  { [void]$cands.Add((Join-Path $env:USERPROFILE '.npm-global\node_modules\@anthropic-ai\claude-code\bin\claude.exe')) }
  if ($env:LOCALAPPDATA) { [void]$cands.Add((Join-Path $env:LOCALAPPDATA 'Programs\claude\claude.exe')) }
  foreach ($p in $cands) { if ($p -and ($p -match '\.exe$') -and (Test-Path -LiteralPath $p -PathType Leaf)) { return $p } }
  return $null
}

function Run-Doctor {
  $fails = 0; $warns = 0
  function Row([string]$level, [string]$name, [string]$detail) {
    $script:doctorFails = if ($level -eq 'FAIL') { $script:doctorFails + 1 } else { $script:doctorFails }
    Write-Host ("[{0,-4}] {1,-14} {2}" -f $level, $name, $detail)
  }
  $script:doctorFails = 0

  $osv = [Environment]::OSVersion.Version
  $caption = ''
  try { $caption = [string](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).Caption } catch {}
  if ($osv.Major -ge 10 -and $osv.Build -ge 10240) { Row 'OK' 'Windows' "$caption $($osv.Major).$($osv.Minor).$($osv.Build)" }
  else { Row 'FAIL' 'Windows' "Windows 10/11 required (detected $($osv.VersionString))" }

  $psv = $PSVersionTable.PSVersion
  $ed = if ($PSVersionTable.PSEdition) { [string]$PSVersionTable.PSEdition } else { 'Desktop' }
  if ($ed -eq 'Desktop' -and $psv.Major -eq 5) { Row 'OK' 'PowerShell' "$psv (Windows PowerShell 5.1)" }
  elseif ($ed -eq 'Core') { Row 'WARN' 'PowerShell' "$psv Core; ClaudePet's UI/voice require Windows PowerShell 5.1 (powershell.exe) - CLI launches it automatically" }
  else { Row 'WARN' 'PowerShell' "$psv" }

  # Home dir
  $h = $script:AppHome
  try {
    $probeDir = if (Test-Path -LiteralPath $h) { $h } else { Split-Path $h -Parent }
    $tf = Join-Path $probeDir ('claudepet-doctor-' + [guid]::NewGuid().ToString('N') + '.tmp')
    [IO.File]::WriteAllText($tf, 'ok'); Remove-Item -LiteralPath $tf -Force
    Row 'OK' 'HomeDir' "$h (writable)"
  } catch { Row 'FAIL' 'HomeDir' "$h not writable: $($_.Exception.Message)" }

  # Runtime package
  try {
    $rt = Get-SourceRuntime
    $missing = @($script:RuntimeFiles | Where-Object { -not (Test-Path -LiteralPath (Join-Path $rt $_)) })
    if ($missing.Count -eq 0) { Row 'OK' 'Runtime' $rt } else { Row 'FAIL' 'Runtime' "missing: $($missing -join ', ')" }
    $font = Join-Path $rt 'fonts\LXGWWenKaiGBLite-Regular.ttf'
    if (Test-Path -LiteralPath $font) { Row 'OK' 'Font' 'LXGW WenKai bundled' } else { Row 'WARN' 'Font' 'bundled font missing; falls back to system Microsoft YaHei UI' }
  } catch { Row 'FAIL' 'Runtime' $_.Exception.Message }

  # Claude Code CLI
  $claudeExe = Find-ClaudeExe
  if (-not $claudeExe) {
    Row 'FAIL' 'ClaudeCode' 'claude.exe not found (install Claude Code CLI and make sure `claude` is on PATH)'
  } else {
    $ver = ''
    try { $ver = ([string](& $claudeExe --version 2>&1 | Select-Object -First 1)).Trim() } catch {}
    $help = ''
    try { $help = ([string]((& $claudeExe --help 2>&1) -join "`n")) } catch {}
    $missFlags = @()
    foreach ($fl in @('--input-format', '--output-format', '--include-partial-messages', '--append-system-prompt', '--session-id')) {
      if ($help -and ($help -notmatch [regex]::Escape($fl))) { $missFlags += $fl }
    }
    if ($missFlags.Count -eq 0) { Row 'OK' 'ClaudeCode' "$ver @ $claudeExe" }
    elseif (-not $help) { Row 'WARN' 'ClaudeCode' "$ver @ $claudeExe (could not read --help; flags unverified)" }
    else { Row 'WARN' 'ClaudeCode' "$ver @ $claudeExe (missing flags: $($missFlags -join ' '))" }
    if ($help -and ($help -notmatch '--effort')) { Row 'WARN' 'ClaudeCode' '--effort flag not listed in --help (Claude Code >= 2.1 recommended)' }
    $setFile = Join-Path $env:USERPROFILE '.claude\settings.json'
    if (Test-Path -LiteralPath $setFile) {
      $hasCred = (Test-Path -LiteralPath (Join-Path $env:USERPROFILE '.claude\.credentials.json'))
      Row 'OK' 'ClaudeAuth' $(if ($hasCred) { '~/.claude/.credentials.json present (subscription login)' } else { '~/.claude/settings.json present' })
    }
  }

  # ffmpeg
  $ff = $null
  try { $ff = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source } catch {}
  if (-not $ff) {
    Row 'FAIL' 'ffmpeg' 'ffmpeg not found on PATH (needed for screen capture; winget install Gyan.FFmpeg)'
  } else {
    $ffver = ''
    try { $ffver = ([string](& $ff -hide_banner -version 2>&1 | Select-Object -First 1)).Trim() } catch {}
    $flt = ''
    try { $flt = ([string]((& $ff -hide_banner -filters 2>&1) -join "`n")) } catch {}
    $hasDda = ($flt -match 'ddagrab'); $hasGdi = ($flt -match 'gdigrab')
    if ($hasDda) { Row 'OK' 'ffmpeg' "$ffver (ddagrab available)" }
    elseif ($hasGdi) { Row 'WARN' 'ffmpeg' "$ffver (no ddagrab; gdigrab fallback will be used - upgrade ffmpeg >= 6 recommended)" }
    else { Row 'FAIL' 'ffmpeg' "$ffver (neither ddagrab nor gdigrab filter found)" }
  }

  # Speech (voice features are optional)
  try {
    Add-Type -AssemblyName System.Speech -ErrorAction Stop
    $voices = @()
    try { $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; $voices = @($s.GetInstalledVoices() | ForEach-Object { $_.VoiceInfo.Name }) } catch {}
    Row 'OK' 'SpeechTTS' $(if ($voices.Count -gt 0) { "$($voices.Count) SAPI voice(s): $($voices -join ', ')" } else { 'no SAPI voices (WinRT OneCore voices will be tried first anyway)' })
    $zhRec = $false
    try { $r = New-Object System.Speech.Recognition.SpeechRecognitionEngine([System.Globalization.CultureInfo]::GetCultureInfo('zh-CN')); $zhRec = $true; try { $r.Dispose() } catch {} } catch {}
    if ($zhRec) { Row 'OK' 'SpeechSTT' 'zh-CN offline recognizer available (hold-to-talk / system audio)' }
    else { Row 'WARN' 'SpeechSTT' 'zh-CN speech recognizer not installed (optional: Settings > Time & Language > Speech)' }
  } catch { Row 'WARN' 'Speech' "System.Speech unavailable: $($_.Exception.Message)" }

  # GitHub Releases (update check)
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/Belate-stay/ClaudePet/releases/latest' -Headers @{ 'User-Agent' = "ClaudePet/$($script:CliVersion)" } -TimeoutSec 6 -ErrorAction Stop
    Row 'OK' 'UpdateCheck' "GitHub reachable; latest release: $($rel.tag_name)"
  } catch {
    if ($_.Exception.Message -match '404') { Row 'WARN' 'UpdateCheck' 'GitHub reachable; no published release yet' }
    else { Row 'WARN' 'UpdateCheck' "GitHub Releases unreachable: $($_.Exception.Message)" }
  }

  Write-Host ''
  if ($script:doctorFails -eq 0) { Write-Host "doctor: all required checks passed."; return 0 }
  Write-Host "doctor: $($script:doctorFails) required check(s) FAILED."
  return 1
}

function Show-Usage {
  Write-Host @"
ClaudePet CLI v$($script:CliVersion)

Usage: claudepet <command>

  start [--no-backend]   Sync runtime to the app home and launch the desktop pet (default)
  stop                   Gracefully stop the pet, backend and voice service
  status                 Show running processes and backend/telemetry summary
  say <text>             Make the pet bubble display a message
  doctor                 Check Windows/PowerShell/Claude Code/ffmpeg/voice/update environment
  version                Print version
  help                   Show this help
"@
}

# ---- dispatch ----
$argv = @($RawArgs)
$cmd = if ($argv.Count -eq 0) { 'start' } else { ([string]$argv[0]).ToLowerInvariant() }
$rest = if ($argv.Count -gt 1) { @($argv[1..($argv.Count - 1)]) } else { @() }

switch ($cmd) {
  'start' {
    $noBackend = @($rest | Where-Object { $_ -in @('--no-backend', '-NoBackend', '--nobackend') }).Count -gt 0
    Start-Pet $noBackend
    exit 0
  }
  'stop'    { Stop-Pet; exit 0 }
  'status'  { Show-Status; exit 0 }
  'say'     { exit (Send-Say $rest) }
  'doctor'  { exit (Run-Doctor) }
  'version' { Write-Host "claudepet $($script:CliVersion)"; exit 0 }
  { $_ -in @('help', '-h', '--help', '/?') } { Show-Usage; exit 0 }
  default { Write-Host "Unknown command: $cmd"; Show-Usage; exit 1 }
}
