param(
  [Parameter(Mandatory=$true)][int]$AgentId,
  [Parameter(Mandatory=$true)][string]$Name,
  [Parameter(Mandatory=$true)][string]$WorkDir,
  [Parameter(Mandatory=$true)][string]$SessionId,
  [Parameter(Mandatory=$true)][string]$PromptFile,
  [switch]$Resume,
  [string]$Model = '',
  [string]$Effort = ''
)

$ErrorActionPreference = 'Continue'
$lv         = $PSScriptRoot
$agentsFile = Join-Path $lv 'agents.json'
$eventsFile = Join-Path $lv 'agent_events.txt'
$logFile    = Join-Path $lv ("agent_{0}.log" -f $AgentId)
$utf8       = New-Object System.Text.UTF8Encoding($false)

try { $Host.UI.RawUI.WindowTitle = "ClaudePet Agent #$AgentId - $Name" } catch {}

function ALog([string]$m) {
  $line = ("{0:HH:mm:ss.fff} {1}" -f (Get-Date), $m)
  try { [IO.File]::AppendAllText($logFile, $line + "`r`n", $utf8) } catch {}
  try { Write-Host $line } catch {}
}

function Update-AgentRecord([hashtable]$patch) {
  $mtx = $null; $locked = $false
  try {
    $mtx = New-Object System.Threading.Mutex($false, 'Global\ClaudePetAgentsLock')
    $locked = $mtx.WaitOne(4000)
    $arr = New-Object System.Collections.ArrayList
    if (Test-Path $agentsFile) {
      try {
        $raw = [IO.File]::ReadAllText($agentsFile, [Text.Encoding]::UTF8)
        if ($raw) {
          $parsed = $raw | ConvertFrom-Json
          if ($parsed -is [System.Array]) { foreach ($it in $parsed) { [void]$arr.Add($it) } }
          elseif ($null -ne $parsed) { [void]$arr.Add($parsed) }
        }
      } catch {}
    }
    $found = $false
    for ($i = 0; $i -lt $arr.Count; $i++) {
      if ([int]$arr[$i].id -eq $AgentId) {
        $ht = @{}
        foreach ($p in $arr[$i].PSObject.Properties) { $ht[$p.Name] = $p.Value }
        foreach ($k in $patch.Keys) { $ht[$k] = $patch[$k] }
        $arr[$i] = [pscustomobject]$ht
        $found = $true
        break
      }
    }
    if (-not $found) {
      $ht = @{
        id = $AgentId; name = $Name; workDir = $WorkDir; sessionId = $SessionId
        status = 'running'; step = '初始化中…'; summary = ''; pid = $PID
        startedAt = (Get-Date).ToString('o'); finishedAt = ''
      }
      foreach ($k in $patch.Keys) { $ht[$k] = $patch[$k] }
      [void]$arr.Add([pscustomobject]$ht)
    }
    $json = ConvertTo-Json -InputObject @($arr) -Depth 5
    [IO.File]::WriteAllText($agentsFile, $json, $utf8)
  } catch {
    ALog "ERR update registry: $($_.Exception.Message)"
  } finally {
    if ($locked -and $null -ne $mtx) { try { $mtx.ReleaseMutex() } catch {} }
    if ($null -ne $mtx) { try { $mtx.Dispose() } catch {} }
  }
}

function Emit-AgentEvent([string]$kind, [string]$summary) {
  $safeSum = ($summary -replace "`r?`n", ' ' -replace '\|', '｜').Trim()
  if ($safeSum.Length -gt 260) { $safeSum = $safeSum.Substring(0, 258) + '…' }
  $line = "$([DateTime]::UtcNow.Ticks)|$kind|$AgentId|$Name|$safeSum`r`n"
  for ($i = 0; $i -lt 5; $i++) {
    try { [IO.File]::AppendAllText($eventsFile, $line, $utf8); return } catch { Start-Sleep -Milliseconds 30 }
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

function Format-Step([string]$toolName, $toolInput) {
  $hint = ''
  try {
    if ($toolInput) {
      if ($toolInput.file_path) { $hint = [IO.Path]::GetFileName([string]$toolInput.file_path) }
      elseif ($toolInput.path)  { $hint = [IO.Path]::GetFileName([string]$toolInput.path) }
      elseif ($toolInput.command) {
        $c = ([string]$toolInput.command -replace '\s+', ' ').Trim()
        $hint = if ($c.Length -gt 24) { $c.Substring(0, 23) + '…' } else { $c }
      }
    }
  } catch {}
  $sfx = if ($hint) { " $hint" } else { '' }
  switch -Regex ($toolName) {
    '^Read$'                { return "📖 读取$sfx" }
    '^(Edit|Write)'         { return "✏️ 编辑$sfx" }
    '^(Bash|PowerShell)'    { return "⚡ 执行$sfx" }
    '^(Glob|Grep|LS)'       { return "🔍 检索$sfx" }
    '^(WebSearch|WebFetch)' { return "🌐 查询资料" }
    default                 { return "🔧 调用 $toolName" }
  }
}

function Clean-Summary([string]$raw) {
  if ([string]::IsNullOrWhiteSpace($raw)) { return '' }
  $s = $raw.Trim()
  $s = [regex]::Replace($s, '(?:\r?\n)+\s*(?:[（(])?(?:跳过|未验证|风险)[:：][\s\S]*$', '').Trim()
  $s = [regex]::Replace($s, '\s*[（(](?:跳过|未验证|风险)[:：][^）)]*[）)]\s*$', '').Trim()
  $s = ($s -replace "`r?`n+", ' ' -replace '\s+', ' ').Trim()
  return $s
}

$claudeExe = Find-ClaudeExe
if (-not $claudeExe) {
  Update-AgentRecord @{ status = 'failed'; step = '未找到 claude.exe'; summary = '未找到 claude.exe'; finishedAt = (Get-Date).ToString('o') }
  Emit-AgentEvent 'failed' '未找到 claude.exe'
  exit 1
}

$promptText = if (Test-Path $PromptFile) { [IO.File]::ReadAllText($PromptFile, [Text.Encoding]::UTF8).Trim() } else { '' }
Remove-Item $PromptFile -Force -ErrorAction SilentlyContinue
if (-not $promptText) {
  Update-AgentRecord @{ status = 'failed'; step = '任务描述为空'; summary = '任务描述为空'; finishedAt = (Get-Date).ToString('o') }
  exit 1
}

$fallbackDir = ''
try { $fallbackDir = [Environment]::GetFolderPath('Desktop') } catch {}
if (-not $fallbackDir -or (-not (Test-Path -LiteralPath $fallbackDir -PathType Container))) { $fallbackDir = $env:USERPROFILE }
$targetDir = if ($WorkDir -and (Test-Path -LiteralPath $WorkDir -PathType Container)) { (Resolve-Path -LiteralPath $WorkDir).Path } else { $fallbackDir }
Update-AgentRecord @{ status = 'running'; pid = $PID; step = '正在启动任务…'; workDir = $targetDir; finishedAt = '' }
ALog "Agent #$AgentId ($Name) starting dir=$targetDir resume=$Resume sid=$SessionId"

$sysNote = "You are an autonomous Claude Code background agent dispatched by ClaudePet Butler. Complete the user's task thoroughly, cleanly, and verify your changes when appropriate. Finish with a concise Chinese summary (1-3 sentences, plain text, no markdown headers, no verification footers) stating what you completed and key results."

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $claudeExe
$psi.WorkingDirectory = $targetDir
$psi.UseShellExecute = $false
$psi.RedirectStandardInput  = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError  = $true
$psi.StandardOutputEncoding = [Text.Encoding]::UTF8
$psi.StandardErrorEncoding  = [Text.Encoding]::UTF8
$psi.CreateNoWindow = $true

$argList = New-Object System.Collections.ArrayList
[void]$argList.Add('-p')
[void]$argList.Add('--permission-mode auto')
[void]$argList.Add('--input-format stream-json')
[void]$argList.Add('--output-format stream-json')
[void]$argList.Add('--verbose')
if ($Resume) {
  [void]$argList.Add("--resume $SessionId")
} else {
  [void]$argList.Add("--session-id $SessionId")
}
if ($Model -and $Model -ne 'default') { [void]$argList.Add("--model $Model") }
if ($Effort -and $Effort -ne 'default') { [void]$argList.Add("--effort $Effort") }
[void]$argList.Add("--append-system-prompt `"$($sysNote.Replace('"', '\"'))`"")
$psi.Arguments = ($argList -join ' ')

$proc = $null
try {
  $proc = [System.Diagnostics.Process]::Start($psi)
  $proc.BeginErrorReadLine()
  Update-AgentRecord @{ step = '💭 分析任务需求…' }

  $payload = @{ type = 'user'; message = @{ role = 'user'; content = $promptText } } | ConvertTo-Json -Depth 5 -Compress
  $bytes = $utf8.GetBytes($payload + "`n")
  $writeTask = $proc.StandardInput.BaseStream.WriteAsync($bytes, 0, $bytes.Length)
  $flushed = $false

  $readTask = $proc.StandardOutput.ReadLineAsync()
  $finalRes = ''
  $lastAssistantText = ''
  $isErr = $false
  $lastPush = [DateTime]::MinValue
  $hardDeadline = (Get-Date).AddMinutes(15)

  while ((Get-Date) -lt $hardDeadline) {
    if ((-not $flushed) -and $writeTask.IsCompleted) {
      $flushed = $true
      try { $proc.StandardInput.BaseStream.Flush(); $proc.StandardInput.Close() } catch {}
    }
    if (-not $readTask.IsCompleted) {
      if ($proc.HasExited) {
        if (-not $readTask.Wait(2000)) { break }
      } else {
        Start-Sleep -Milliseconds 35
        continue
      }
    }
    $line = $readTask.Result
    if ($null -eq $line) { break }
    $ev = $null
    try { $ev = $line | ConvertFrom-Json -ErrorAction Stop } catch { $ev = $null }
    if ($null -ne $ev) {
      $et = [string]$ev.type
      if ($et -eq 'system' -and [string]$ev.subtype -eq 'init' -and $ev.session_id) {
        $SessionId = [string]$ev.session_id
        Update-AgentRecord @{ sessionId = $SessionId; step = '💭 制定执行方案…' }
      } elseif ($et -eq 'assistant' -and $ev.message -and $ev.message.content) {
        foreach ($blk in $ev.message.content) {
          if ($blk.type -eq 'tool_use' -and $blk.name) {
            $stLbl = Format-Step ([string]$blk.name) $blk.input
            ALog "STEP: $stLbl"
            if (([DateTime]::UtcNow - $lastPush).TotalMilliseconds -ge 250) {
              $lastPush = [DateTime]::UtcNow
              Update-AgentRecord @{ step = $stLbl }
            }
          } elseif ($blk.type -eq 'text' -and $blk.text) {
            $lastAssistantText = [string]$blk.text
          }
        }
      } elseif ($et -eq 'result') {
        $isErr = [bool]$ev.is_error
        if ($ev.result) { $finalRes = [string]$ev.result }
        break
      }
    }
    $readTask = $proc.StandardOutput.ReadLineAsync()
  }

  if ([string]::IsNullOrWhiteSpace($finalRes) -and (-not [string]::IsNullOrWhiteSpace($lastAssistantText))) {
    $finalRes = $lastAssistantText
  }
  $clean = Clean-Summary $finalRes
  if ($isErr -or [string]::IsNullOrWhiteSpace($clean)) {
    $errMsg = if ($clean) { $clean } else { '任务未能正常完成，可在任务面板打开终端查看详情。' }
    Update-AgentRecord @{ status = 'failed'; step = '执行异常'; summary = $errMsg; finishedAt = (Get-Date).ToString('o') }
    Emit-AgentEvent 'failed' $errMsg
    ALog "FAILED: $errMsg"
  } else {
    Update-AgentRecord @{ status = 'done'; step = '已完成'; summary = $clean; finishedAt = (Get-Date).ToString('o') }
    Emit-AgentEvent 'done' $clean
    ALog "DONE: $clean"
  }
} catch {
  $em = $_.Exception.Message
  Update-AgentRecord @{ status = 'failed'; step = '启动失败'; summary = $em; finishedAt = (Get-Date).ToString('o') }
  Emit-AgentEvent 'failed' $em
  ALog "FATAL: $em"
} finally {
  try { if ($null -ne $proc -and (-not $proc.HasExited)) { $proc.Kill() } } catch {}
}
