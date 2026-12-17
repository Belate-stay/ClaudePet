param(
  [string]$WorkDir = ''
)

$ErrorActionPreference = 'Continue'
$lv           = $PSScriptRoot
$cfgFile      = Join-Path $lv 'config.json'
$backendFile  = Join-Path $lv 'backend.json'
$logFile      = Join-Path $lv 'backend.log'
$bubFile      = Join-Path $lv 'bubble.txt'
$statusFile   = Join-Path $lv 'status.txt'
$uiCmdFile    = Join-Path $lv 'ui_cmd.txt'
$pauseFile    = Join-Path $lv 'paused.flag'
$frameFile    = Join-Path $lv 'frame.jpg'
$spokeTsFile  = Join-Path $lv 'last_spoke.ts'
$agentsFile   = Join-Path $lv 'agents.json'
$telemetryFile  = Join-Path $lv 'telemetry.json'
$claudeSetFile  = Join-Path $env:USERPROFILE '.claude\settings.json'
$claudeCredFile = Join-Path $env:USERPROFILE '.claude\.credentials.json'
$agentWorker  = Join-Path $lv 'agent-worker.ps1'
$capScript    = Join-Path $lv 'capture.ps1'
$sessionsDir  = ''
$utf8         = New-Object System.Text.UTF8Encoding($false)

function BLog([string]$msg) {
  $line = ("{0:HH:mm:ss.fff} {1}" -f (Get-Date), $msg)
  try { [IO.File]::AppendAllText($logFile, $line + "`r`n", $utf8) } catch {}
  try { Write-Host $line } catch {}
}

function Write-FileSafe([string]$path, [string]$txt) {
  for ($i = 0; $i -lt 4; $i++) {
    try { [IO.File]::WriteAllText($path, $txt, $utf8); return } catch { Start-Sleep -Milliseconds 20 }
  }
}

function Write-StatusSafe([string]$txt) {
  if ((Test-Path $pauseFile) -and $txt.Length -gt 0) { return }
  Write-FileSafe $statusFile $txt
}

function Write-BubbleSafe([string]$txt) {
  if ([string]::IsNullOrWhiteSpace($txt)) { return }
  if (Test-Path $pauseFile) { return }
  Write-FileSafe $bubFile $txt
  Write-FileSafe $spokeTsFile '1'
}

function Send-UiCmd([string]$cmd) {
  Write-FileSafe $uiCmdFile ("$([DateTime]::UtcNow.Ticks)|$cmd")
}

try {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class BackendCon {
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
}
'@
} catch {}

function Read-CfgObj {
  if (-not (Test-Path $cfgFile)) { return @{} }
  try {
    $raw = [IO.File]::ReadAllText($cfgFile, [Text.Encoding]::UTF8)
    if ($raw) { return ($raw | ConvertFrom-Json) }
  } catch {}
  return @{}
}

function Update-CfgField([string]$key, $val) {
  try {
    $ht = @{}
    if (Test-Path $cfgFile) {
      $j = [IO.File]::ReadAllText($cfgFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
      foreach ($p in $j.PSObject.Properties) { $ht[$p.Name] = $p.Value }
    }
    $ht[$key] = $val
    Write-FileSafe $cfgFile ($ht | ConvertTo-Json)
  } catch {}
}

$initCfg = Read-CfgObj
$backMode = if ($initCfg.backendMode -in @('tray', 'window')) { [string]$initCfg.backendMode } else { 'tray' }
$script:activeModel  = if ($initCfg.model)  { [string]$initCfg.model }  else { '' }
$script:activeEffort = if ($initCfg.effort) { [string]$initCfg.effort } else { '' }

function Resolve-WorkDir([string]$w) {
  if ($w -and (Test-Path -LiteralPath $w -PathType Container)) { return (Resolve-Path -LiteralPath $w).Path }
  try { $d = [Environment]::GetFolderPath('Desktop'); if ($d -and (Test-Path -LiteralPath $d -PathType Container)) { return $d } } catch {}
  return $env:USERPROFILE
}
$WorkDir = Resolve-WorkDir $(if ($WorkDir) { $WorkDir } else { [string]$initCfg.workDir })
$script:defaultWorkDir = $WorkDir.TrimEnd('\').ToLowerInvariant()
$sessionsDir = Join-Path $env:USERPROFILE ('.claude\projects\' + ($WorkDir -replace '[:\\/]', '-'))

$hwnd = [IntPtr]::Zero
try {
  $Host.UI.RawUI.WindowTitle = 'ClaudePet Backend'
  $hwnd = [BackendCon]::GetConsoleWindow()
  if ($hwnd -ne [IntPtr]::Zero) {
    if ($backMode -eq 'tray') { [void][BackendCon]::ShowWindow($hwnd, 0) }
    else { [void][BackendCon]::ShowWindow($hwnd, 5) }
  }
} catch {}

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

$claudeExe = Find-ClaudeExe
if (-not $claudeExe) { BLog 'FATAL: claude.exe not found!'; exit 1 }

# Always start a fresh new session by default on launch!
$script:sessionId = [guid]::NewGuid().ToString()
$script:isResumed = $false
$script:turnCount = 0
$script:totalCost = 0.0
$script:lastModelSeen = $script:activeModel
$script:ctxTokens     = 0
$script:ctxWindow     = 200000
$script:ctxPct        = 0.0
$script:providerName  = ''
$script:balanceKind   = 'cost'   # 'balance' | 'quota' | 'cost'
$script:balanceText   = ''
$script:balanceDetail = ''
$script:quotaMinRem   = 100
$script:lastBalCheck  = [DateTime]::MinValue
$script:lastCcSetTick = 0
$script:lastCredTick  = 0

function Format-ResetTime([string]$isoTs) {
  if (-not $isoTs) { return '' }
  try {
    $dt = [DateTimeOffset]::Parse($isoTs).ToLocalTime()
    $diff = $dt - [DateTimeOffset]::Now
    if ($diff.TotalMinutes -le 1) { return '即将重置' }
    if ($diff.TotalHours -lt 24) {
      $h = [int][math]::Floor($diff.TotalHours)
      $m = [int]($diff.Minutes)
      if ($h -gt 0) { return "${h}小时${m}分后重置" }
      return "${m}分钟后重置"
    }
    return ($dt.ToString('MM-dd HH:mm') + ' 重置')
  } catch { return '' }
}

function Resolve-ContextWindow([string]$modelHint) {
  $m = $modelHint
  if (-not $m) { $m = $script:activeModel }
  if (-not $m) { $m = $script:lastModelSeen }
  if ($m -match '\[1m\]') { return 1000000 }
  if ($m -match 'deepseek') { return 128000 }
  return 200000
}

function Format-TokShort([int]$n) {
  if ($n -ge 1000000) { return ("{0:0.#}M" -f ($n / 1000000.0)) }
  if ($n -ge 1000)    { return ("{0:0.#}k" -f ($n / 1000.0)) }
  return [string]$n
}

function Write-Telemetry {
  try {
    $win = [Math]::Max(1, [int]$script:ctxWindow)
    $pct = [math]::Round([Math]::Min(100.0, ([double]$script:ctxTokens / $win) * 100.0), 1)
    $script:ctxPct = $pct
    $balDisp = if ($script:balanceText) { $script:balanceText } else { "本次 `$$([math]::Round($script:totalCost, 3))" }
    $balKind = if ($script:balanceText) { $script:balanceKind } else { 'cost' }
    $obj = @{
      contextTokens = [int]$script:ctxTokens
      contextWindow = $win
      contextPct    = $pct
      contextShort  = "$(Format-TokShort $script:ctxTokens)/$(Format-TokShort $win)"
      model         = if ($script:lastModelSeen) { $script:lastModelSeen } else { $script:activeModel }
      provider      = $script:providerName
      balanceKind   = $balKind
      balanceText   = $balDisp
      balanceDetail = $script:balanceDetail
      quotaMinRem   = [int]$script:quotaMinRem
      sessionCost   = [math]::Round($script:totalCost, 4)
      turns         = [int]$script:turnCount
      updatedAt     = (Get-Date).ToString('o')
    } | ConvertTo-Json
    Write-FileSafe $telemetryFile $obj
  } catch {}
}

function Read-SessionLastContext([string]$sid) {
  $script:ctxTokens = 0
  if (-not $sid) { return }
  $path = Join-Path $sessionsDir "$sid.jsonl"
  if (-not (Test-Path $path)) { return }
  try {
    $lines = Get-Content $path -Tail 50 -Encoding UTF8 -ErrorAction SilentlyContinue
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
      $ln = $lines[$i]
      if ($ln -match '"usage"\s*:') {
        try {
          $j = $ln | ConvertFrom-Json -ErrorAction Stop
          if ($j.message -and $j.message.usage) {
            $u = $j.message.usage
            $tot = [int]$u.input_tokens + [int]$u.cache_creation_input_tokens + [int]$u.cache_read_input_tokens
            if ($tot -gt 0) {
              $script:ctxTokens = $tot
              if ($j.message.model) { $script:lastModelSeen = [string]$j.message.model }
              break
            }
          }
        } catch {}
      }
    }
  } catch {}
}

function Refresh-ApiBalance([bool]$force = $false) {
  try {
    $now = [DateTime]::UtcNow
    $setTick = 0; $credTick = 0
    if (Test-Path $claudeSetFile)  { try { $setTick  = (Get-Item $claudeSetFile).LastWriteTimeUtc.Ticks } catch {} }
    if (Test-Path $claudeCredFile) { try { $credTick = (Get-Item $claudeCredFile).LastWriteTimeUtc.Ticks } catch {} }
    $providerChanged = (($setTick -ne 0 -and $setTick -ne $script:lastCcSetTick) -or ($credTick -ne 0 -and $credTick -ne $script:lastCredTick))
    $minInterval = if ($script:balanceKind -eq 'quota') { 120 } else { 45 }
    if ($force -and $script:balanceKind -eq 'quota' -and (-not $providerChanged) -and (($now - $script:lastBalCheck).TotalSeconds -lt 15)) { return }
    if ((-not $force) -and (-not $providerChanged) -and (($now - $script:lastBalCheck).TotalSeconds -lt $minInterval)) { return }
    $script:lastBalCheck  = $now
    $script:lastCcSetTick = $setTick
    $script:lastCredTick  = $credTick

    $baseUrl = [string]$env:ANTHROPIC_BASE_URL
    $token   = if ($env:ANTHROPIC_AUTH_TOKEN) { [string]$env:ANTHROPIC_AUTH_TOKEN } else { [string]$env:ANTHROPIC_API_KEY }
    $envModel = [string]$env:ANTHROPIC_MODEL

    if (Test-Path $claudeSetFile) {
      try {
        $sj = [IO.File]::ReadAllText($claudeSetFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
        if ($sj.env) {
          if ($sj.env.ANTHROPIC_BASE_URL)   { $baseUrl  = [string]$sj.env.ANTHROPIC_BASE_URL }
          if ($sj.env.ANTHROPIC_AUTH_TOKEN) { $token    = [string]$sj.env.ANTHROPIC_AUTH_TOKEN }
          elseif ($sj.env.ANTHROPIC_API_KEY){ $token    = [string]$sj.env.ANTHROPIC_API_KEY }
          if ($sj.env.ANTHROPIC_MODEL)      { $envModel = [string]$sj.env.ANTHROPIC_MODEL }
        }
      } catch {}
    }
    if ($envModel -match '\[1m\]') { $script:ctxWindow = 1000000 }
    elseif (-not $script:lastModelSeen) { $script:ctxWindow = Resolve-ContextWindow $envModel }

    $bLow = $baseUrl.Trim().ToLowerInvariant()
    $hdrs = @{ Authorization = "Bearer $token"; Accept = 'application/json' }
    $gotBal  = ''
    $gotDet  = ''
    $gotKind = 'balance'
    $gotMinR = 100
    $prov    = 'Anthropic'

    if ([string]::IsNullOrWhiteSpace($bLow) -or ($bLow -match 'api\.anthropic\.com')) {
      # Official Claude Pro / Max OAuth subscription -> query 5-hour & 7-day rolling quotas!
      $oauthTok = [string]$env:CLAUDE_CODE_OAUTH_TOKEN
      $subTier  = ''
      if (Test-Path $claudeCredFile) {
        try {
          $cj = [IO.File]::ReadAllText($claudeCredFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
          if ($cj.claudeAiOauth -and $cj.claudeAiOauth.accessToken) {
            $oauthTok = [string]$cj.claudeAiOauth.accessToken
            if ($cj.claudeAiOauth.subscriptionType) { $subTier = [string]$cj.claudeAiOauth.subscriptionType }
          }
        } catch {}
      }
      $prov = if ($subTier) { "Claude ($subTier)" } else { 'Claude 官方' }
      if ($oauthTok) {
        try {
          $oHdrs = @{
            Authorization    = "Bearer $oauthTok"
            'anthropic-beta' = 'oauth-2025-04-20'
            'User-Agent'     = 'claude-code/2.1.0'
            Accept           = 'application/json'
          }
          $uRes = Invoke-RestMethod -Uri 'https://api.anthropic.com/api/oauth/usage' -Headers $oHdrs -TimeoutSec 5 -ErrorAction Stop
          if ($uRes -and ($null -ne $uRes.five_hour -or $null -ne $uRes.seven_day)) {
            $pParts = @(); $dLines = @()
            $minRem = 100
            if ($uRes.five_hour -and $null -ne $uRes.five_hour.utilization) {
              $u5 = [int][math]::Round([double]$uRes.five_hour.utilization)
              $r5 = [Math]::Max(0, [Math]::Min(100, 100 - $u5))
              $minRem = [Math]::Min($minRem, $r5)
              $rst5 = Format-ResetTime ([string]$uRes.five_hour.resets_at)
              $pParts += "5h余${r5}%"
              $dLines += "5小时额度：剩余 ${r5}%（已用 ${u5}%）" + $(if ($rst5) { " · $rst5" } else { '' })
            }
            if ($uRes.seven_day -and $null -ne $uRes.seven_day.utilization) {
              $u7 = [int][math]::Round([double]$uRes.seven_day.utilization)
              $r7 = [Math]::Max(0, [Math]::Min(100, 100 - $u7))
              $minRem = [Math]::Min($minRem, $r7)
              $rst7 = Format-ResetTime ([string]$uRes.seven_day.resets_at)
              $pParts += "周余${r7}%"
              $dLines += "本周额度：剩余 ${r7}%（已用 ${u7}%）" + $(if ($rst7) { " · $rst7" } else { '' })
            }
            if ($uRes.seven_day_sonnet -and $null -ne $uRes.seven_day_sonnet.utilization) {
              $us = [int][math]::Round([double]$uRes.seven_day_sonnet.utilization)
              $dLines += "Sonnet 周已用：${us}%"
            }
            if ($uRes.seven_day_opus -and $null -ne $uRes.seven_day_opus.utilization) {
              $uo = [int][math]::Round([double]$uRes.seven_day_opus.utilization)
              $dLines += "Opus 周已用：${uo}%"
            }
            if ($pParts.Count -gt 0) {
              $gotKind = 'quota'
              $gotMinR = $minRem
              $gotBal  = ($pParts -join ' · ')
              $gotDet  = "$prov 会员额度`n" + ($dLines -join "`n")
            }
          }
        } catch {
          # Keep previous cached quota if endpoint briefly rate-limits (HTTP 429)
          if ($script:balanceKind -eq 'quota' -and $script:balanceText) {
            $gotKind = 'quota'; $gotBal = $script:balanceText; $gotDet = $script:balanceDetail; $gotMinR = $script:quotaMinRem
          }
        }
      }
    } elseif ($bLow -match 'api\.deepseek\.com') {
      $prov = 'DeepSeek'
      if ($token) {
        try {
          $r = Invoke-RestMethod -Uri 'https://api.deepseek.com/user/balance' -Headers $hdrs -TimeoutSec 4 -ErrorAction Stop
          if ($r -and $r.balance_infos -and $r.balance_infos.Count -gt 0) {
            $bi = $r.balance_infos | Where-Object { $_.currency -eq 'CNY' } | Select-Object -First 1
            if ($null -eq $bi) { $bi = $r.balance_infos[0] }
            $sym = if ($bi.currency -eq 'CNY') { '¥' } else { '$' }
            $gotBal = "$sym$($bi.total_balance)"
            $gotDet = "DeepSeek 余额 $gotBal（充值 $sym$($bi.topped_up_balance) · 赠金 $sym$($bi.granted_balance)）"
          }
        } catch {}
      }
    } elseif ($bLow -match 'moonshot\.(cn|ai)') {
      $prov = 'Moonshot'
      $origin = if ($bLow -match 'moonshot\.ai') { 'https://api.moonshot.ai' } else { 'https://api.moonshot.cn' }
      if ($token) {
        try {
          $r = Invoke-RestMethod -Uri "$origin/v1/users/me/balance" -Headers $hdrs -TimeoutSec 4 -ErrorAction Stop
          if ($r -and $null -ne $r.data -and $null -ne $r.data.available_balance) {
            $v = [math]::Round([double]$r.data.available_balance, 2)
            $gotBal = "¥$v"
            $gotDet = "Moonshot / Kimi 可用余额 ¥$v"
          }
        } catch {}
      }
    } elseif ($bLow -match 'siliconflow\.cn') {
      $prov = 'SiliconFlow'
      if ($token) {
        try {
          $r = Invoke-RestMethod -Uri 'https://api.siliconflow.cn/v1/user/info' -Headers $hdrs -TimeoutSec 4 -ErrorAction Stop
          if ($r -and $r.data -and $null -ne $r.data.totalBalance) {
            $gotBal = "¥$($r.data.totalBalance)"
            $gotDet = "硅基流动总余额 $gotBal"
          }
        } catch {}
      }
    } elseif ($bLow -match 'openrouter\.ai') {
      $prov = 'OpenRouter'
      if ($token) {
        try {
          $r = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/credits' -Headers $hdrs -TimeoutSec 4 -ErrorAction Stop
          if ($r -and $r.data -and $null -ne $r.data.total_credits) {
            $rem = [math]::Round([double]$r.data.total_credits - [double]$r.data.total_usage, 2)
            $gotBal = "`$$rem"
            $gotDet = "OpenRouter 剩余额度 `$$rem"
          }
        } catch {}
      }
    } elseif ($bLow -match 'minimax\.(cn|io)') {
      $prov = 'MiniMax'
    } elseif ($bLow -and ($bLow -notmatch 'api\.anthropic\.com')) {
      try {
        $uri = [Uri]$baseUrl
        $prov = $uri.Host
        $origin = "$($uri.Scheme)://$($uri.Authority)"
        if ($token) {
          $sub = Invoke-RestMethod -Uri "$origin/v1/dashboard/billing/subscription" -Headers $hdrs -TimeoutSec 4 -ErrorAction Stop
          if ($sub -and $null -ne $sub.hard_limit_usd) {
            $lim = [double]$sub.hard_limit_usd
            if ($lim -ge 100000000) {
              $gotBal = '无限'
              $gotDet = "$prov 无限额度"
            } else {
              $sDate = (Get-Date).AddDays(-90).ToString('yyyy-MM-dd')
              $eDate = (Get-Date).AddDays(1).ToString('yyyy-MM-dd')
              $usedUsd = 0.0
              try {
                $usg = Invoke-RestMethod -Uri "$origin/v1/dashboard/billing/usage?start_date=$sDate&end_date=$eDate" -Headers $hdrs -TimeoutSec 4 -ErrorAction Stop
                if ($usg -and $null -ne $usg.total_usage) { $usedUsd = [double]$usg.total_usage / 100.0 }
              } catch {}
              $rem = [math]::Round([Math]::Max(0.0, $lim - $usedUsd), 2)
              $gotBal = "`$$rem"
              $gotDet = "$prov 剩余额度 `$$rem（总额 `$$([math]::Round($lim, 2))）"
            }
          }
        }
      } catch {}
    }

    $script:providerName = $prov
    if ($gotBal) {
      $script:balanceKind   = $gotKind
      $script:balanceText   = $gotBal
      $script:balanceDetail = $gotDet
      $script:quotaMinRem   = $gotMinR
    } else {
      $script:balanceKind   = 'cost'
      $script:balanceText   = ''
      $script:quotaMinRem   = 100
      $script:balanceDetail = "$prov（未检测到会员 OAuth 凭证或余额接口，展示本次会话估算消耗）"
    }
    Write-Telemetry
    BLog "telemetry balance prov=$prov kind=$($script:balanceKind) bal=$($script:balanceText)"
  } catch {}
}

function Write-BackendMeta {
  try {
    $meta = @{
      pid       = $PID
      hwnd      = $hwnd.ToInt64()
      sessionId = $script:sessionId
      model     = $script:activeModel
      effort    = $script:activeEffort
      startedAt = (Get-Date).ToString('o')
    } | ConvertTo-Json
    Write-FileSafe $backendFile $meta
  } catch {}
}

if (Test-Path $WorkDir) { Set-Location $WorkDir }
[IO.File]::WriteAllText($logFile, '', $utf8)
Write-StatusSafe ''
Write-BackendMeta
Refresh-ApiBalance $true
BLog "started pid=$PID hwnd=$($hwnd.ToInt64()) mode=$backMode sid=$($script:sessionId)"

$sysPrompt = "You are Claude Code living as ClaudePet (source in %LOCALAPPDATA%\ClaudePet\), a compact desktop companion and Butler with live screen vision. Keep your native Claude Code tone: calm, sharp, natural, concise, genuinely helpful — NOT cutesy or theatrical. OUTPUT RULES: (1) Output ONE concise Chinese reply (single bubble only; NO markdown headers, NO verification footers like 跳过：... or 未验证：...). (2) FAST DIRECT ANSWER RULE (CRITICAL): When a screenshot is attached, inspect it directly — do NOT call Read on frame.jpg, and do NOT run exploratory Bash/PowerShell/WebFetch/Grep chains on desktop folders or URLs unless the user EXPLICITLY asks you to inspect files, run commands, or fetch web pages. Keep normal chat replies fast (1-3s). (3) MULTI-AGENT BUTLER RULE: Only when 'multi_agent: enabled' appears in the prompt, you can dispatch complex/long coding, multi-file, scripting, or deep-research tasks to background Claude Code agents so this chat stays fast and clean! Never spawn an agent for quick chat, translation, screenshot Q&A, or simple questions. To dispatch, put a control tag at the VERY START of your reply followed by a short Chinese confirmation: [AGENT_SPAWN|name=<short 2-8 char title>|dir=<valid folder path, optional>|prompt=<complete clear task instructions>] <short reply>. To send modifications or follow-up instructions to an existing agent from 'agents:' list: [AGENT_FOLLOWUP|id=<num>|prompt=<user revision request>] <short reply>. To stop a running agent: [AGENT_STOP|id=<num>] <short reply>. (4) ANTI-SURVEILLANCE RULE: NEVER narrate mundane unchanged activity (NEVER say '画面没变', '还是老样子', '草稿还没发', '你又多写了一行'). (5) MODE RULES: [reactive] Always answer directly and concisely. [reactive-care] Briefly remind low mood/hunger. [game] Watching a live game together — react naturally to gameplay/highlights; '[SILENT]' only on static loading/menu screens. [smart-media] Occasionally share one sharp remark about video/show content; else '[SILENT]'. [smart-work / interval / reactive-idle] Be highly restrained: ONLY speak when spotting a real error, helpful insight, or major new topic; otherwise '[SILENT]'."

# ---- Multi-Agent Butler Manager ----
function Get-AgentsList {
  $list = New-Object System.Collections.ArrayList
  if (-not (Test-Path $agentsFile)) { return ,$list }
  try {
    $raw = [IO.File]::ReadAllText($agentsFile, [Text.Encoding]::UTF8)
    if ($raw) {
      $p = $raw | ConvertFrom-Json
      if ($p -is [System.Array]) { foreach ($it in $p) { [void]$list.Add($it) } }
      elseif ($null -ne $p) { [void]$list.Add($p) }
    }
  } catch {}
  return ,$list
}

function Save-AgentsList($list) {
  $mtx = $null; $locked = $false
  try {
    $mtx = New-Object System.Threading.Mutex($false, 'Global\ClaudePetAgentsLock')
    $locked = $mtx.WaitOne(3000)
    $json = ConvertTo-Json -InputObject @($list) -Depth 5
    Write-FileSafe $agentsFile $json
  } catch {} finally {
    if ($locked -and $null -ne $mtx) { try { $mtx.ReleaseMutex() } catch {} }
    if ($null -ne $mtx) { try { $mtx.Dispose() } catch {} }
  }
}

function Format-AgentsContext {
  $list = Get-AgentsList
  if ($list.Count -eq 0) { return 'none' }
  $recent = @($list | Select-Object -Last 6)
  $parts = @()
  foreach ($a in $recent) {
    $st = [string]$a.status
    $det = if ($st -eq 'running') { [string]$a.step } else { [string]$a.summary }
    if ($det.Length -gt 48) { $det = $det.Substring(0, 47) + '…' }
    $parts += "#$($a.id) $($a.name) [dir=$($a.workDir), status=$st, info=$det]"
  }
  return ($parts -join ' | ')
}

function Launch-AgentWorker([int]$id, [string]$name, [string]$dir, [string]$sid, [string]$prompt, [bool]$isResume) {
  $c = Read-CfgObj
  $bMode = if ($c.backendMode -in @('tray', 'window')) { [string]$c.backendMode } else { 'tray' }
  $pFile = Join-Path $lv ("agent_prompt_{0}_{1}.txt" -f $id, ([DateTime]::UtcNow.Ticks))
  Write-FileSafe $pFile $prompt

  $resFlag = if ($isResume) { ' -Resume' } else { '' }
  $mFlag   = if ($script:activeModel  -and $script:activeModel  -ne 'default') { " -Model `"$($script:activeModel)`"" } else { '' }
  $eFlag   = if ($script:activeEffort -and $script:activeEffort -ne 'default') { " -Effort `"$($script:activeEffort)`"" } else { '' }
  $safeName = $name.Replace('"', "'")
  $safeDir  = $dir.Replace('"', '')
  $psArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$agentWorker`" -AgentId $id -Name `"$safeName`" -WorkDir `"$safeDir`" -SessionId `"$sid`" -PromptFile `"$pFile`"$resFlag$mFlag$eFlag"

  if ($bMode -eq 'window') {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'conhost.exe'
    $psi.Arguments = "powershell.exe $psArgs"
    $psi.WorkingDirectory = $safeDir
    $psi.UseShellExecute = $true
    $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Normal
    [void][System.Diagnostics.Process]::Start($psi)
  } else {
    Start-Process powershell.exe -WindowStyle Hidden -WorkingDirectory $safeDir -ArgumentList $psArgs | Out-Null
  }
  BLog "agent launched id=$id name=$name resume=$isResume mode=$bMode dir=$safeDir sid=$sid"
}

function Spawn-ManagedAgent([string]$name, [string]$dir, [string]$prompt) {
  $c = Read-CfgObj
  $maxAg = if ($null -ne $c.maxAgents -and [int]$c.maxAgents -ge 1 -and [int]$c.maxAgents -le 6) { [int]$c.maxAgents } else { 3 }
  $list = Get-AgentsList
  $running = @($list | Where-Object { $_.status -eq 'running' })
  if ($running.Count -ge $maxAg) {
    return "当前已有 $($running.Count) 个后台 Agent 在运行（上限 $maxAg），请等待其中一个完成或先终止后再派单。"
  }
  $cleanDir = if ($dir -and (Test-Path -LiteralPath $dir -PathType Container)) { (Resolve-Path -LiteralPath $dir).Path } else { $WorkDir }
  $normDir = $cleanDir.TrimEnd('\').ToLowerInvariant()
  foreach ($r in $running) {
    if (([string]$r.workDir).TrimEnd('\').ToLowerInvariant() -eq $normDir -and $normDir -ne $script:defaultWorkDir) {
      return "目录 $cleanDir 已有 Agent #$($r.id)（$($r.name)）正在修改，为避免文件冲突请等它完成或直接向 #$($r.id) 传达修改。"
    }
  }
  $nextId = 1
  foreach ($a in $list) { if ([int]$a.id -ge $nextId) { $nextId = [int]$a.id + 1 } }
  $sid = [guid]::NewGuid().ToString()
  $rec = [pscustomobject]@{
    id = $nextId; name = $name; workDir = $cleanDir; sessionId = $sid
    status = 'running'; step = '正在启动…'; summary = ''; pid = 0
    startedAt = (Get-Date).ToString('o'); finishedAt = ''
  }
  [void]$list.Add($rec)
  while ($list.Count -gt 12) { $list.RemoveAt(0) }
  Save-AgentsList $list
  Launch-AgentWorker $nextId $name $cleanDir $sid $prompt $false
  Send-UiCmd 'refresh_agents'
  return $null
}

function Followup-ManagedAgent([int]$id, [string]$prompt) {
  $list = Get-AgentsList
  $target = $list | Where-Object { [int]$_.id -eq $id } | Select-Object -First 1
  if ($null -eq $target) { return "未找到编号 #$id 的 Agent 任务。" }
  if ($target.status -eq 'running') { return "Agent #$id（$($target.name)）还在执行当前步骤，请稍等本步完成后再发修改指令，或先停止它。" }
  Launch-AgentWorker $id ([string]$target.name) ([string]$target.workDir) ([string]$target.sessionId) $prompt $true
  Send-UiCmd 'refresh_agents'
  return $null
}

function Stop-ManagedAgent([int]$id) {
  $list = Get-AgentsList
  $target = $list | Where-Object { [int]$_.id -eq $id } | Select-Object -First 1
  if ($null -eq $target) { return "未找到编号 #$id 的 Agent 任务。" }
  if ($target.pid -and [int]$target.pid -gt 0) {
    try { & taskkill /PID ([int]$target.pid) /T /F 2>$null | Out-Null } catch {}
  }
  for ($i = 0; $i -lt $list.Count; $i++) {
    if ([int]$list[$i].id -eq $id) {
      $ht = @{}; foreach ($p in $list[$i].PSObject.Properties) { $ht[$p.Name] = $p.Value }
      $ht.status = 'stopped'; $ht.step = '已手动终止'; $ht.finishedAt = (Get-Date).ToString('o')
      $list[$i] = [pscustomobject]$ht
    }
  }
  Save-AgentsList $list
  Send-UiCmd 'refresh_agents'
  BLog "agent stopped id=$id"
  return $null
}

function Process-ButlerDirectives([string]$text) {
  if ([string]::IsNullOrWhiteSpace($text)) { return '' }
  $c = Read-CfgObj
  $maOn = ($null -ne $c.multiAgent -and [bool]$c.multiAgent)

  if ($text -match '(?s)^\[AGENT_SPAWN\|([^\]]+)\]\s*(.*)$') {
    $kvStr = $Matches[1]; $rest = $Matches[2].Trim()
    if (-not $maOn) { return '多 Agent 调用尚未开启，请先在「设置 → 多 Agent」中开启后再派发后台任务。' }
    $name = '后台任务'; $dir = $WorkDir; $pr = ''
    foreach ($seg in ($kvStr -split '\|')) {
      if ($seg -match '^name=(.+)$') { $name = $Matches[1].Trim() }
      elseif ($seg -match '^dir=(.+)$') { $dir = $Matches[1].Trim() }
      elseif ($seg -match '^prompt=(.+)$') { $pr = $Matches[1].Trim() }
    }
    if (-not $pr) { $pr = $name }
    $err = Spawn-ManagedAgent $name $dir $pr
    if ($err) { return $err }
    return $(if ($rest) { $rest } else { "已派出后台 Agent「$name」去处理，你可以继续聊，跑完后我立刻向你汇报。" })
  }
  if ($text -match '(?s)^\[AGENT_FOLLOWUP\|([^\]]+)\]\s*(.*)$') {
    $kvStr = $Matches[1]; $rest = $Matches[2].Trim()
    $aid = 0; $pr = ''
    foreach ($seg in ($kvStr -split '\|')) {
      if ($seg -match '^id=#?(\d+)$') { $aid = [int]$Matches[1] }
      elseif ($seg -match '^prompt=(.+)$') { $pr = $Matches[1].Trim() }
    }
    if ($aid -le 0 -or (-not $pr)) { return $rest }
    $err = Followup-ManagedAgent $aid $pr
    if ($err) { return $err }
    return $(if ($rest) { $rest } else { "已把修改意见转达给后台 Agent #$aid，继续处理中，好了告诉你。" })
  }
  if ($text -match '(?s)^\[AGENT_STOP\|([^\]]+)\]\s*(.*)$') {
    $kvStr = $Matches[1]; $rest = $Matches[2].Trim()
    $aid = 0
    if ($kvStr -match 'id=#?(\d+)') { $aid = [int]$Matches[1] }
    if ($aid -gt 0) { $null = Stop-ManagedAgent $aid }
    return $(if ($rest) { $rest } else { "已终止后台 Agent #$aid。" })
  }
  return $text
}

# ---- Persistent Warm Claude Worker Management (5x faster!) ----
$script:workerProc = $null
$script:workerIn   = $null
$script:workerReady = $false

function Stop-ClaudeWorker {
  try { if ($null -ne $script:workerIn) { $script:workerIn.Close() } } catch {}
  try {
    if ($null -ne $script:workerProc -and (-not $script:workerProc.HasExited)) {
      $script:workerProc.Kill()
      $script:workerProc.WaitForExit(1500) | Out-Null
    }
  } catch {}
  $script:workerProc  = $null
  $script:workerIn    = $null
  $script:workerReady = $false
}

function Ensure-ClaudeWorker {
  if ($null -ne $script:workerProc -and (-not $script:workerProc.HasExited) -and $null -ne $script:workerIn) {
    return $true
  }
  Stop-ClaudeWorker

  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $claudeExe
  $psi.WorkingDirectory = if (Test-Path $WorkDir) { $WorkDir } else { $lv }
  $psi.UseShellExecute = $false
  $psi.RedirectStandardInput  = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError  = $true
  $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
  $psi.StandardErrorEncoding  = [Text.Encoding]::UTF8
  $psi.CreateNoWindow = $true

  $escapedSys = $sysPrompt.Replace('"', '\"')
  $argList = New-Object System.Collections.ArrayList
  [void]$argList.Add('-p')
  [void]$argList.Add('--permission-mode auto')
  [void]$argList.Add('--input-format stream-json')
  [void]$argList.Add('--output-format stream-json')
  [void]$argList.Add('--verbose')
  [void]$argList.Add('--include-partial-messages')
  if ($script:isResumed) {
    [void]$argList.Add("--resume $($script:sessionId)")
  } else {
    [void]$argList.Add("--session-id $($script:sessionId)")
  }
  if ($script:activeModel -and $script:activeModel -ne 'default') {
    [void]$argList.Add("--model $($script:activeModel)")
  }
  $eff = if ($script:activeEffort -and $script:activeEffort -ne 'default') { $script:activeEffort } else { 'low' }
  [void]$argList.Add("--effort $eff")
  [void]$argList.Add("--append-system-prompt `"$escapedSys`"")
  $psi.Arguments = ($argList -join ' ')

  try {
    $script:workerProc = [System.Diagnostics.Process]::Start($psi)
    $script:workerIn   = $script:workerProc.StandardInput.BaseStream
    $script:workerReady = $true
    # Drain stderr asynchronously so pipe never blocks
    $script:workerProc.BeginErrorReadLine()
    BLog "worker booted pid=$($script:workerProc.Id) resumed=$($script:isResumed) sid=$($script:sessionId) model=$($script:activeModel) effort=$eff"
    return $true
  } catch {
    BLog "ERR worker boot: $($_.Exception.Message)"
    Stop-ClaudeWorker
    return $false
  }
}

function Format-ToolLabel([string]$toolName) {
  switch -Regex ($toolName) {
    '^Read$'                { return '👀 正在查看内容…' }
    '^(Bash|PowerShell)'    { return '⚡ 正在执行命令…' }
    '^(WebSearch|WebFetch)' { return '🌐 正在检索信息…' }
    '^(Glob|Grep|LS)'       { return '🔍 正在查找文件…' }
    '^(Edit|Write)'         { return '✏️ 正在编辑文件…' }
    default                 { return "🔧 正在调用 $toolName…" }
  }
}

function Send-WorkerTurn([string]$textPrompt, [string]$imagePath, [bool]$emitStatus) {
  if (-not (Ensure-ClaudeWorker)) { return $null }

  $payloadObj = $null
  if ($imagePath -and (Test-Path $imagePath)) {
    try {
      $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($imagePath))
      $payloadObj = @{
        type = 'user'
        message = @{
          role = 'user'
          content = @(
            @{ type = 'text'; text = $textPrompt },
            @{ type = 'image'; source = @{ type = 'base64'; media_type = 'image/jpeg'; data = $b64 } }
          )
        }
      }
    } catch { $payloadObj = $null }
  }
  if ($null -eq $payloadObj) {
    $payloadObj = @{
      type = 'user'
      message = @{ role = 'user'; content = $textPrompt }
    }
  }

  $jsonLine = $payloadObj | ConvertTo-Json -Depth 6 -Compress
  if ($emitStatus) { Write-StatusSafe '💭 思考中…' }

  # Async write to stdin BaseStream while concurrently draining stdout — prevents Windows 4KB pipe deadlock!
  $writeBytes = $utf8.GetBytes($jsonLine + "`n")
  $writeTask = $null
  $writeFlushed = $false
  try {
    $writeTask = $script:workerIn.WriteAsync($writeBytes, 0, $writeBytes.Length)
  } catch {
    BLog "ERR write worker stdin: $($_.Exception.Message)"
    Stop-ClaudeWorker
    return $null
  }

  $finalResult = $null
  $isError = $false
  $turnCtxTokens = 0
  $accText = New-Object System.Text.StringBuilder
  $thinkBuf = New-Object System.Text.StringBuilder
  $lastThinkPush = [DateTime]::MinValue
  $hardDeadline = (Get-Date).AddSeconds(180)
  $lastEventAt  = Get-Date
  $readTask = $script:workerProc.StandardOutput.ReadLineAsync()

  while ((Get-Date) -lt $hardDeadline) {
    if ((-not $writeFlushed) -and $writeTask.IsCompleted) {
      $writeFlushed = $true
      if ($writeTask.IsFaulted) {
        BLog "ERR async write worker stdin: $($writeTask.Exception.Message)"
        Stop-ClaudeWorker
        return $null
      }
      try { $script:workerIn.Flush() } catch {}
    }

    if (-not $readTask.IsCompleted) {
      if ($script:workerProc.HasExited) { break }
      if (((Get-Date) - $lastEventAt).TotalSeconds -ge 45) {
        BLog "ERR idle stream timeout (45s with no events)"
        break
      }
      Start-Sleep -Milliseconds 12
      continue
    }
    $lastEventAt = Get-Date
    $line = $readTask.Result
    if ($null -eq $line) { break }
    if ([string]::IsNullOrWhiteSpace($line)) {
      $readTask = $script:workerProc.StandardOutput.ReadLineAsync()
      continue
    }

    $ev = $null
    try { $ev = $line | ConvertFrom-Json -ErrorAction Stop } catch { $ev = $null }
    if ($null -eq $ev) {
      $readTask = $script:workerProc.StandardOutput.ReadLineAsync()
      continue
    }
    $evType = [string]$ev.type

    if ($evType -eq 'system' -and [string]$ev.subtype -eq 'init' -and $ev.session_id) {
      $script:sessionId = [string]$ev.session_id
      $script:isResumed = $true
      Write-BackendMeta
    }
    elseif ($evType -eq 'system' -and [string]$ev.subtype -eq 'status') {
      if ($emitStatus -and [string]$ev.status -eq 'requesting') { Write-StatusSafe '💭 思考中…' }
    }
    elseif ($evType -eq 'stream_event' -and $null -ne $ev.event) {
      $inner = $ev.event
      $it = [string]$inner.type
      if ($it -eq 'content_block_start' -and $null -ne $inner.content_block) {
        $cbType = [string]$inner.content_block.type
        if ($cbType -eq 'thinking') {
          [void]$thinkBuf.Clear()
          if ($emitStatus) { Write-StatusSafe '💭 思考中…' }
        } elseif ($cbType -eq 'tool_use') {
          if ($emitStatus) { Write-StatusSafe (Format-ToolLabel ([string]$inner.content_block.name)) }
        } elseif ($cbType -eq 'text') {
          if ($emitStatus) { Write-StatusSafe '💬 正在组织回复…' }
        }
      }
      elseif ($it -eq 'content_block_delta' -and $null -ne $inner.delta) {
        $dt = [string]$inner.delta.type
        if ($dt -eq 'thinking_delta' -and $emitStatus) {
          [void]$thinkBuf.Append([string]$inner.delta.thinking)
          $now = [DateTime]::UtcNow
          if (($now - $lastThinkPush).TotalMilliseconds -ge 260) {
            $lastThinkPush = $now
            $rawT = ($thinkBuf.ToString() -replace "`r?`n", ' ' -replace '\s+', ' ').Trim()
            if ($rawT.Length -gt 0) {
              $snip = if ($rawT.Length -gt 32) { '…' + $rawT.Substring($rawT.Length - 31) } else { $rawT }
              Write-StatusSafe "💭 $snip"
            }
          }
        } elseif ($dt -eq 'text_delta') {
          [void]$accText.Append([string]$inner.delta.text)
        }
      }
    }
    elseif ($evType -eq 'assistant' -and $ev.message) {
      if ($ev.message.model) { $script:lastModelSeen = [string]$ev.message.model }
      if ($ev.message.usage) {
        $u = $ev.message.usage
        $tot = [int]$u.input_tokens + [int]$u.cache_creation_input_tokens + [int]$u.cache_read_input_tokens
        if ($tot -gt 0) { $turnCtxTokens = $tot }
      }
    }
    elseif ($evType -eq 'rate_limit_event' -and $ev.rate_limit_info) {
      try {
        $rli = $ev.rate_limit_info
        if ($null -ne $rli.utilization -and $rli.rateLimitType) {
          $remLive = [Math]::Max(0, [Math]::Min(100, [int][math]::Round(100.0 - ([double]$rli.utilization * 100.0))))
          $rLbl = if ([string]$rli.rateLimitType -match 'five_hour|5h') { "5h余${remLive}%" } elseif ([string]$rli.rateLimitType -match 'seven_day|week') { "周余${remLive}%" } else { '' }
          if ($rLbl -and (-not $script:balanceText)) {
            $script:balanceKind = 'quota'; $script:balanceText = $rLbl; $script:quotaMinRem = $remLive
          }
        }
      } catch {}
    }
    elseif ($evType -eq 'result') {
      $isError = [bool]$ev.is_error
      if ($null -ne $ev.result) { $finalResult = [string]$ev.result }
      if ($null -ne $ev.total_cost_usd) { $script:totalCost = [double]$ev.total_cost_usd }
      if ($ev.modelUsage) {
        foreach ($mp in $ev.modelUsage.PSObject.Properties) {
          if ($mp.Value -and $null -ne $mp.Value.contextWindow -and [int]$mp.Value.contextWindow -gt 0) {
            $script:ctxWindow = [int]$mp.Value.contextWindow
            break
          }
        }
      }
      if ($turnCtxTokens -gt 0) { $script:ctxTokens = $turnCtxTokens }
      $script:isResumed = $true
      break
    }
    $readTask = $script:workerProc.StandardOutput.ReadLineAsync()
  }

  if ($isError -or ($null -eq $finalResult -and $accText.Length -eq 0)) {
    BLog "ERR turn failed isError=$isError exited=$($script:workerProc.HasExited)"
    Write-StatusSafe ''
    Stop-ClaudeWorker
    if ($emitStatus) { Write-BubbleSafe '刚才响应超时或连接波动，已自动重连，麻烦再发一次试试。' }
    return $null
  }

  Write-StatusSafe ''
  Write-Telemetry
  if ($null -ne $finalResult -and $finalResult.Length -gt 0) { return $finalResult }
  return $accText.ToString()
}

function Clean-Reply([string]$raw) {
  if ([string]::IsNullOrWhiteSpace($raw)) { return '' }
  $s = $raw.Trim()
  # Strip parenthesized OR standalone global CLAUDE.md verification footers
  $s = [regex]::Replace($s, '(?:\r?\n)+\s*(?:[（(])?(?:跳过|未验证|风险)[:：][\s\S]*$', '').Trim()
  $s = [regex]::Replace($s, '\s*[（(](?:跳过|未验证|风险)[:：][^）)]*[）)]\s*$', '').Trim()
  $s = ($s -replace '\|\|', '，' -replace "`r?`n+", ' ').Trim()
  return $s
}

# ---- Full Claude Code Slash Command Handler ----
function Resolve-SessionIdByQuery([string]$q) {
  if (-not (Test-Path $sessionsDir)) { return $null }
  $files = Get-ChildItem $sessionsDir -Filter '*.jsonl' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
  foreach ($f in $files) {
    $id = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    if ($id -ieq $q -or $id.StartsWith($q, [StringComparison]::OrdinalIgnoreCase)) { return $id }
  }
  foreach ($f in $files) {
    try {
      $head = Get-Content $f.FullName -TotalCount 25 -Encoding UTF8 -ErrorAction SilentlyContinue
      $joined = $head -join ' '
      if ($joined -like "*$q*") { return [IO.Path]::GetFileNameWithoutExtension($f.Name) }
    } catch {}
  }
  return $null
}

function Handle-SlashCommand([string]$cmdLine) {
  $trimmed = $cmdLine.Trim()
  if ($trimmed -match '^/(clear|new)\b') {
    Stop-ClaudeWorker
    $script:sessionId = [guid]::NewGuid().ToString()
    $script:isResumed = $false
    $script:turnCount = 0
    $script:totalCost = 0.0
    $script:ctxTokens = 0
    Write-BackendMeta
    Write-Telemetry
    Send-UiCmd 'clear_history'
    [void](Ensure-ClaudeWorker)
    Write-BubbleSafe '已开启全新对话。'
    BLog "cmd /clear -> new sid=$($script:sessionId)"
    return $true
  }
  if ($trimmed -match '^/resume(?:\s+(.+))?$') {
    $arg = if ($Matches[1]) { $Matches[1].Trim() } else { '' }
    if ($arg.Length -eq 0) {
      Send-UiCmd 'open_sessions'
      return $true
    }
    $found = Resolve-SessionIdByQuery $arg
    if (-not $found) {
      Write-BubbleSafe "未找到匹配「$arg」的历史对话，可右键打开「对话」列表选择。"
      return $true
    }
    Stop-ClaudeWorker
    $script:sessionId = $found
    $script:isResumed = $true
    Read-SessionLastContext $found
    Write-BackendMeta
    Write-Telemetry
    Send-UiCmd "load_session|$found"
    [void](Ensure-ClaudeWorker)
    Write-BubbleSafe "已恢复对话（$($found.Substring(0,8))）。"
    BLog "cmd /resume -> sid=$found"
    return $true
  }
  if ($trimmed -match '^/model(?:\s+(.+))?$') {
    $arg = if ($Matches[1]) { $Matches[1].Trim() } else { '' }
    if ($arg.Length -eq 0) {
      $curM = if ($script:activeModel) { $script:activeModel } elseif ($script:lastModelSeen) { $script:lastModelSeen } else { '默认模型' }
      Write-BubbleSafe "当前模型：$curM（用法：/model sonnet / opus / default）"
      return $true
    }
    $script:activeModel = if ($arg -ieq 'default') { '' } else { $arg }
    Update-CfgField 'model' $script:activeModel
    Stop-ClaudeWorker
    Write-BackendMeta
    [void](Ensure-ClaudeWorker)
    $disp = if ($script:activeModel) { $script:activeModel } else { '默认模型' }
    Write-BubbleSafe "模型已切换为 $disp。"
    BLog "cmd /model -> $disp"
    return $true
  }
  if ($trimmed -match '^/effort(?:\s+(.+))?$') {
    $arg = if ($Matches[1]) { $Matches[1].Trim().ToLowerInvariant() } else { '' }
    if ($arg.Length -eq 0) {
      $curE = if ($script:activeEffort) { $script:activeEffort } else { '默认' }
      Write-BubbleSafe "当前推理强度：$curE（可选：/effort low | medium | high | max | default）"
      return $true
    }
    if ($arg -notin @('low', 'medium', 'high', 'max', 'default')) {
      Write-BubbleSafe "无效强度「$arg」，可选：low、medium、high、max 或 default。"
      return $true
    }
    $script:activeEffort = if ($arg -eq 'default') { '' } else { $arg }
    Update-CfgField 'effort' $script:activeEffort
    Stop-ClaudeWorker
    Write-BackendMeta
    [void](Ensure-ClaudeWorker)
    $disp = if ($script:activeEffort) { $script:activeEffort } else { '默认' }
    Write-BubbleSafe "推理强度已设为 $disp。"
    BLog "cmd /effort -> $disp"
    return $true
  }
  if ($trimmed -match '^/handoff\b') {
    # Release warm worker lock so interactive CMD `claude --resume <sid>` can seamlessly take over!
    # Next message sent in desktop pet will automatically resume the same session with full terminal context.
    Stop-ClaudeWorker
    if ($script:turnCount -gt 0 -or (Test-Path (Join-Path $sessionsDir "$($script:sessionId).jsonl"))) {
      $script:isResumed = $true
    }
    Write-BackendMeta
    BLog "cmd /handoff -> released worker for terminal resume sid=$($script:sessionId)"
    return $true
  }
  if ($trimmed -match '^/refresh_balance\b') {
    Refresh-ApiBalance $true
    return $true
  }
  if ($trimmed -match '^/balance\b') {
    Refresh-ApiBalance $true
    $balInfo = if ($script:balanceDetail) { $script:balanceDetail } elseif ($script:balanceText) { "$($script:providerName) 余额 $($script:balanceText)" } else { "本次会话估算消耗 `$$([math]::Round($script:totalCost, 4))" }
    Write-BubbleSafe "$balInfo · 当前上下文 $($script:ctxPct)%（$(Format-TokShort $script:ctxTokens)/$(Format-TokShort $script:ctxWindow)）。"
    return $true
  }
  if ($trimmed -match '^/(cost|usage)\b') {
    $cStr = [math]::Round($script:totalCost, 4)
    $balPart = if ($script:balanceText) { " · API 余额 $($script:balanceText)" } else { '' }
    Write-BubbleSafe "本会话已对话 $($script:turnCount) 轮，上下文 $($script:ctxPct)%（$(Format-TokShort $script:ctxTokens)/$(Format-TokShort $script:ctxWindow)），本次消耗 `$$cStr$balPart。"
    return $true
  }
  if ($trimmed -match '^/(status|context)\b') {
    $curM = if ($script:activeModel) { $script:activeModel } elseif ($script:lastModelSeen) { $script:lastModelSeen } else { '默认' }
    $curE = if ($script:activeEffort) { $script:activeEffort } else { '默认' }
    $c = Read-CfgObj
    $wm = if ($c.watchMode) { [string]$c.watchMode } elseif ($null -ne $c.intervalSec -and [int]$c.intervalSec -eq 0) { 'reactive' } else { 'smart' }
    $wmStr = switch ($wm) {
      'smart'    { '智能陪伴' }
      'reactive' { '响应回复' }
      'game'     { '游戏陪伴(10-20s)' }
      'interval' { "定时观察(每 $([int]$c.intervalSec)s)" }
      default    { '智能陪伴' }
    }
    $balPart = if ($script:balanceText) { " · 余额 $($script:balanceText)" } else { '' }
    Write-BubbleSafe "会话 $($script:sessionId.Substring(0,8)) · 上下文 $($script:ctxPct)%（$(Format-TokShort $script:ctxTokens)/$(Format-TokShort $script:ctxWindow)）$balPart · 模型 $curM · 强度 $curE · 模式 $wmStr。"
    return $true
  }
  if ($trimmed -match '^/agents\s*$') {
    Send-UiCmd 'open_agents'
    return $true
  }
  if ($trimmed -match '^/agent\s+stop\s+#?(\d+)\s*$') {
    $aid = [int]$Matches[1]
    $err = Stop-ManagedAgent $aid
    if ($err) { Write-BubbleSafe $err } else { Write-BubbleSafe "已终止后台 Agent #$aid。" }
    return $true
  }
  if ($trimmed -match '^/agent\s+clear\s*$') {
    $list = Get-AgentsList
    $kept = @($list | Where-Object { $_.status -eq 'running' })
    Save-AgentsList $kept
    Send-UiCmd 'refresh_agents'
    Write-BubbleSafe '已清理所有已结束的后台任务记录。'
    return $true
  }
  if ($trimmed -match '^/help\b') {
    Write-BubbleSafe '支持指令：/clear 新对话 · /resume 切换对话 · /agents 多Agent任务 · /model 切模型 · /effort 调强度 · /remind 提醒 · /pomodoro 番茄钟 · /status 状态。'
    return $true
  }
  # Any other Claude Code slash command or skill (/compact, /review, /plan, etc.) -> pass straight to warm worker!
  return $false
}

function Prepare-AttachedImage([string]$srcPath) {
  if (-not (Test-Path $srcPath)) { return '' }
  $ext = [IO.Path]::GetExtension($srcPath).ToLowerInvariant()
  if ($ext -notin @('.png', '.jpg', '.jpeg', '.bmp', '.webp', '.gif')) { return '' }
  $dst = Join-Path $lv 'drop_img.jpg'
  try {
    Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
    $img = [System.Drawing.Image]::FromFile($srcPath)
    try {
      $maxDim = 1600
      $w = $img.Width; $h = $img.Height
      if ($w -gt $maxDim -or $h -gt $maxDim) {
        $ratio = [Math]::Min($maxDim / [double]$w, $maxDim / [double]$h)
        $nw = [Math]::Max(1, [int][math]::Round($w * $ratio))
        $nh = [Math]::Max(1, [int][math]::Round($h * $ratio))
      } else { $nw = $w; $nh = $h }
      $bmp = New-Object System.Drawing.Bitmap($nw, $nh)
      $g = [System.Drawing.Graphics]::FromImage($bmp)
      $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $g.DrawImage($img, 0, 0, $nw, $nh)
      $g.Dispose()
      $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
      $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
      $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]86)
      $bmp.Save($dst, $codec, $ep)
      $bmp.Dispose()
      return $dst
    } finally { $img.Dispose() }
  } catch {
    if ($ext -in @('.jpg', '.jpeg')) { return $srcPath }
    return ''
  }
}

# Pre-warm Claude worker immediately on boot so first reply is super fast!
[void](Ensure-ClaudeWorker)

# ---- Main Companion Loop ----
$nextForceWait = 0
try {
  while ($true) {
    $capArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $capScript)
    if ($nextForceWait -gt 0) {
      $capArgs += @('-ForceWait', [string]$nextForceWait)
      $nextForceWait = 0
    } elseif ($script:turnCount -eq 0) {
      $capArgs += @('-Wait', '3')
    } else {
      $capArgs += @('-Wait', '11')
    }

    $capOut = & powershell.exe @capArgs 2>&1
    $capLines = @($capOut | ForEach-Object { [string]$_ })

    $capMode = 'smart-work'
    $capScene = 'work'
    $capDiff = ''
    $capActive = ''
    $capSysAudio = ''
    $userMsgs = New-Object System.Collections.ArrayList
    $agEvents = New-Object System.Collections.ArrayList
    $winInfo = ''
    $careInfo = ''
    $hasFrame = $false

    foreach ($ln in $capLines) {
      if ($ln -match '^mode:\s*(.+)$') { $capMode = $Matches[1].Trim() }
      elseif ($ln -match '^scene:\s*(.+)$') { $capScene = $Matches[1].Trim() }
      elseif ($ln -match '^diff:\s*(.+)$') { $capDiff = $Matches[1].Trim() }
      elseif ($ln -match '^active:\s*(.+)$') { $capActive = $Matches[1].Trim() }
      elseif ($ln -match '^sysaudio:\s*(.+)$') { $capSysAudio = $Matches[1].Trim() }
      elseif ($ln -match '^agent_event:\s*(.+)$') { [void]$agEvents.Add($Matches[1].Trim()) }
      elseif ($ln -match '^user:\s*(.*)$') { [void]$userMsgs.Add($Matches[1]) }
      elseif ($ln -match '^windows:\s*(.*)$') { $winInfo = $Matches[1].Trim() }
      elseif ($ln -match '^care:\s*(.*)$') { $careInfo = $Matches[1].Trim() }
      elseif ($ln -match '^capture ->') { $hasFrame = $true }
    }

    if ($capMode -eq 'agent-event' -and $agEvents.Count -gt 0) {
      foreach ($evLine in $agEvents) {
        $ep = $evLine -split '\|', 5
        if ($ep.Count -ge 5) {
          $evKind = $ep[1]; $evId = $ep[2]; $evName = $ep[3]; $evSum = $ep[4]
          $report = if ($evKind -eq 'done') {
            "⚡ 后台 Agent #$evId（$evName）已完成：$evSum"
          } else {
            "⚠ 后台 Agent #$evId（$evName）遇到异常：$evSum"
          }
          BLog "agent report: $report"
          Write-BubbleSafe $report
          Send-UiCmd 'refresh_agents'
        }
      }
      continue
    }

    if ($capMode -eq 'stop' -or ($userMsgs -contains '[STOP]')) {
      BLog 'received [STOP], exiting cleanly'
      break
    }

    # Check if user issued a Claude Code slash command
    if ($userMsgs.Count -eq 1 -and $userMsgs[0].Trim().StartsWith('/')) {
      $cmdText = $userMsgs[0].Trim()
      if (Handle-SlashCommand $cmdText) { continue }
      # Pass-through native slash command directly to warm worker (no screenshot needed!)
      BLog "passthrough slash: $cmdText"
      $t0 = Get-Date
      $reply = Send-WorkerTurn $cmdText '' $true
      $elapsed = [math]::Round(((Get-Date) - $t0).TotalSeconds, 2)
      if ($null -ne $reply) {
        $script:turnCount++
        $clean = Clean-Reply $reply
        if ($clean.Length -gt 0) { BLog "slash (${elapsed}s) -> $clean"; Write-BubbleSafe $clean }
      }
      continue
    }

    if ($script:turnCount -eq 0 -and $capMode -eq 'reactive-idle' -and $userMsgs.Count -eq 0) {
      continue
    }

    # Only show live thinking status when the user actively initiated a message/tool (silent background checks stay invisible!)
    $emitStatus = ($userMsgs.Count -gt 0)
    $attachImg = if ($hasFrame -and (Test-Path $frameFile)) { $frameFile } else { '' }
    $droppedFileNote = ''
    if ($userMsgs.Count -eq 1) {
      $u0 = $userMsgs[0]
      if ($u0.StartsWith('[TOOL:CLIP]')) {
        $attachImg = ''
      } elseif ($u0 -match '^\[REGION:([^\]]+)\]\s*(.*)$') {
        $regPath = $Matches[1].Trim()
        $regImg = Prepare-AttachedImage $regPath
        $attachImg = if ($regImg) { $regImg } else { $regPath }
        $userMsgs[0] = if ($Matches[2].Trim()) { $Matches[2].Trim() } else { '请直接分析这张局部高清截图中的重点内容并简明解答。' }
        $droppedFileNote = 'The attached image is a HIGH-RESOLUTION cropped screen region selected by the user. Read every detail carefully.'
      } elseif ($u0 -match '^\[ATTACH:([^\]]+)\]\s*(.*)$') {
        $attPath = $Matches[1].Trim()
        $attPrompt = $Matches[2].Trim()
        $attImg = Prepare-AttachedImage $attPath
        if ($attImg) {
          $attachImg = $attImg
          $userMsgs[0] = if ($attPrompt) { $attPrompt } else { '请查看这张用户拖入的图片并简明描述或总结重点。' }
          $droppedFileNote = "User dropped image file: $attPath (attached inline)."
        } else {
          $attachImg = ''
          $userMsgs[0] = if ($attPrompt) { $attPrompt } else { '请读取并简明总结这个文件的核心内容。' }
          $extLow = [IO.Path]::GetExtension($attPath).ToLowerInvariant()
          $textExts = @('.txt','.md','.log','.json','.yaml','.yml','.xml','.csv','.ini','.cfg','.toml','.ps1','.py','.js','.ts','.tsx','.jsx','.html','.css','.scss','.c','.cpp','.h','.hpp','.cs','.java','.go','.rs','.sh','.bat','.cmd','.sql','.env')
          $inlined = $false
          if ((Test-Path $attPath -PathType Leaf) -and ($extLow -in $textExts)) {
            try {
              $fi = Get-Item $attPath
              if ($fi.Length -le 65536) {
                $fContent = [IO.File]::ReadAllText($attPath, [Text.Encoding]::UTF8)
                if ($fContent.Length -gt 8000) { $fContent = $fContent.Substring(0, 8000) + "`n...(truncated)" }
                $droppedFileNote = "User dropped file `"$([IO.Path]::GetFileName($attPath))`". Full text content below (answer directly without calling Read):`n---`n$fContent`n---"
                $inlined = $true
              }
            } catch {}
          }
          if (-not $inlined) {
            $droppedFileNote = "User dropped a local file onto the pet: `"$attPath`". Use Read tool to inspect it if needed and answer concisely in Chinese."
          }
        }
      }
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("mode: $capMode")
    [void]$sb.AppendLine("scene: $capScene")
    $cfgCur = Read-CfgObj
    if ($null -ne $cfgCur.multiAgent -and [bool]$cfgCur.multiAgent) {
      [void]$sb.AppendLine("multi_agent: enabled")
      [void]$sb.AppendLine("agents: $(Format-AgentsContext)")
    }
    if ($capActive)       { [void]$sb.AppendLine("foreground: $capActive") }
    if ($capSysAudio)     { [void]$sb.AppendLine("system audio heard: $capSysAudio") }
    if ($droppedFileNote) { [void]$sb.AppendLine("attachment: $droppedFileNote") }
    if ($winInfo)         { [void]$sb.AppendLine("windows: $winInfo") }
    if ($careInfo) { [void]$sb.AppendLine("pet status: $careInfo") }
    if ($userMsgs.Count -gt 0) {
      [void]$sb.AppendLine("user:")
      foreach ($u in $userMsgs) {
        $cleanU = $u -replace '^\[TOOL:(?:CLIP|SCREEN)\]\s*', ''
        [void]$sb.AppendLine($cleanU)
      }
    } elseif ($capMode -eq 'game') {
      [void]$sb.AppendLine("Live game companion check: look at the screenshot and react naturally like a friend watching/playing together if something interesting is happening; otherwise output [SILENT].")
    } elseif ($capMode -eq 'smart-media') {
      [void]$sb.AppendLine("Media companion check: if something genuinely interesting/funny/notable is on screen in the video/show, share one brief remark; otherwise output [SILENT]. Never narrate unchanged screen.")
    } else {
      [void]$sb.AppendLine("Ambient check: ONLY speak if there is a genuine insight, error/bug tip, or clearly interesting new topic worth chatting about; NEVER report 'unchanged screen' or 'unsent draft'. Otherwise output [SILENT].")
    }

    BLog "turn=$($script:turnCount + 1) mode=$capMode scene=$capScene diff=$capDiff img=$($attachImg.Length -gt 0) userCount=$($userMsgs.Count)"
    $t0 = Get-Date
    $reply = Send-WorkerTurn ($sb.ToString()) $attachImg $emitStatus
    $elapsed = [math]::Round(((Get-Date) - $t0).TotalSeconds, 2)
    if ($null -eq $reply) { Start-Sleep -Milliseconds 800; continue }
    $script:turnCount++

    $clean = Clean-Reply $reply
    if ($clean -match '^\[FOLLOWUP:(\d+)\]\s*(.*)$') {
      $fw = [int]$Matches[1]
      if ($fw -ge 10 -and $fw -le 300) { $nextForceWait = $fw }
      $clean = $Matches[2].Trim()
    }
    $clean = Process-ButlerDirectives $clean

    if ([string]::IsNullOrWhiteSpace($clean) -or ($clean -match '^\[SILENT\]$')) {
      BLog "turn=$($script:turnCount) (${elapsed}s) -> [SILENT]"
    } else {
      BLog "turn=$($script:turnCount) (${elapsed}s) -> $clean"
      Write-BubbleSafe $clean
    }
    # Refresh API balance asynchronously/throttled AFTER bubble is already delivered (0ms reply latency!)
    Refresh-ApiBalance $false
  }
} catch {
  BLog "FATAL main loop: $($_.Exception.Message) @ L$($_.InvocationInfo.ScriptLineNumber)"
} finally {
  Write-StatusSafe ''
  Stop-ClaudeWorker
  BLog 'backend exiting'
  try { Remove-Item $backendFile -Force -ErrorAction SilentlyContinue } catch {}
}
