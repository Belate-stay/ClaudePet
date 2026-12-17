param(
  [int]$Wait = 0,
  [int]$ForceWait = 0,
  [switch]$SayOnly,
  [switch]$SkipCapture,
  [int]$Width = 800,
  [int]$Quality = 6,
  [string]$Bubble = '',
  [string]$Out = (Join-Path $PSScriptRoot 'frame.jpg')
)

$inbox        = Join-Path $PSScriptRoot 'inbox.txt'
$posFile      = Join-Path $PSScriptRoot 'inbox.pos'
$cfgFile      = Join-Path $PSScriptRoot 'config.json'
$bubFile      = Join-Path $PSScriptRoot 'bubble.txt'
$pauseFile    = Join-Path $PSScriptRoot 'paused.flag'
$dndFile      = Join-Path $PSScriptRoot 'dnd.flag'
$typingFile   = Join-Path $PSScriptRoot 'typing.ts'
$stateFile    = Join-Path $PSScriptRoot 'pet_state.json'
$careTsFile   = Join-Path $PSScriptRoot 'last_care.ts'
$spokeTsFile  = Join-Path $PSScriptRoot 'last_spoke.ts'
$prevFrame    = Join-Path $PSScriptRoot 'prev_frame.jpg'
$prevWinFile  = Join-Path $PSScriptRoot 'prev_win.txt'
$agEvFile     = Join-Path $PSScriptRoot 'agent_events.txt'
$agEvPosFile  = Join-Path $PSScriptRoot 'agent_events.pos'
$utf8         = New-Object System.Text.UTF8Encoding($false)

Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue

function Read-AllTextShared([string]$p) {
  if (-not (Test-Path $p)) { return '' }
  for ($i = 0; $i -lt 4; $i++) {
    $fs = $null; $sr = $null
    try {
      $fs = New-Object System.IO.FileStream($p, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
      return $sr.ReadToEnd()
    } catch { Start-Sleep -Milliseconds 25 }
    finally {
      if ($sr) { $sr.Dispose() } elseif ($fs) { $fs.Dispose() }
    }
  }
  return ''
}

function Read-LinesShared([string]$p) {
  $raw = Read-AllTextShared $p
  if ([string]::IsNullOrEmpty($raw)) { return @() }
  $arr = $raw -split "`r?`n"
  if ($arr.Count -gt 0 -and $arr[$arr.Count - 1] -eq '') {
    if ($arr.Count -eq 1) { return @() }
    return @($arr[0..($arr.Count - 2)])
  }
  return @($arr)
}

function Ensure-WinProbeType {
  if ('PetWinProbe' -as [type]) { return }
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class PetWinProbe {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(IntPtr clsNull, string title);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT r);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int nIndex);
}
'@ -ErrorAction SilentlyContinue
}

# Detect foreground process, title, fullscreen flag, and classify into game | media | work
function Get-ForegroundContext {
  $res = [pscustomobject]@{ proc = ''; title = ''; fullscreen = $false; scene = 'work'; sig = ''; meeting = $false }
  try {
    Ensure-WinProbeType
    [void][PetWinProbe]::SetProcessDpiAwarenessContext([IntPtr](-4))
    $fg = [PetWinProbe]::GetForegroundWindow()
    if ($fg -eq [IntPtr]::Zero) { return $res }
    $sb = New-Object System.Text.StringBuilder 256
    [void][PetWinProbe]::GetWindowText($fg, $sb, 256)
    $title = $sb.ToString().Trim()
    [uint32]$pidOut = 0
    [void][PetWinProbe]::GetWindowThreadProcessId($fg, [ref]$pidOut)
    $procName = ''
    if ($pidOut -gt 0) {
      try { $procName = (Get-Process -Id $pidOut -ErrorAction Stop).ProcessName } catch {}
    }
    $r = New-Object PetWinProbe+RECT
    $sw = [PetWinProbe]::GetSystemMetrics(0)
    $sh = [PetWinProbe]::GetSystemMetrics(1)
    $isFs = $false
    if ([PetWinProbe]::GetWindowRect($fg, [ref]$r) -and $sw -gt 0 -and $sh -gt 0) {
      $rw = $r.Right - $r.Left; $rh = $r.Bottom - $r.Top
      if ($rw -ge ($sw - 8) -and $rh -ge ($sh - 8)) { $isFs = $true }
    }

    $pLow = $procName.ToLowerInvariant()
    $tLow = $title.ToLowerInvariant()

    # Known non-game shells/browsers/IDEs/office apps
    $nonGameRe = '^(explorer|searchhost|shellexperiencehost|startmenuexperiencehost|msedge|chrome|firefox|brave|opera|arc|code|devenv|cursor|windsurf|antigravity|idea64|pycharm64|webstorm64|rider64|clion64|goland64|androidstudio|studio64|windowsterminal|powershell|pwsh|cmd|conhost|winword|excel|powerpnt|wps|wpp|et|notion|obsidian|typora|onenote|notepad|notepad\+\+|wechat|weixin|qq|tim|dingtalk|feishu|lark|slack|discord|telegram|wpscloudsvr|acrobat|foxitpdfreader|applicationframehost|systemsettings|taskmgr|gameviewer)$'
    $mediaProcRe = '^(potplayermini64|potplayermini|potplayer|mpv|vlc|qqlive|iqiyi|youku|bilibili|qqplayer|kmplayer|mpc-hc64|mpc-be64|iina|cloudmusic|qqmusic|spotify)$'
    $mediaTitleRe = '(bilibili|哔哩哔哩|腾讯视频|爱奇艺|优酷|芒果tv|youtube|netflix|twitch|斗鱼|虎牙|抖音|直播|电影|动漫|番剧|剧集|综艺|在线观看|高清完整版)'
    $gameProcRe = '(valorant|cs2|csgo|tslgame|r5apex|overwatch|league of legends|leagueclient|dota2|genshinimpact|yuanshen|starrail|zenlesszonezero|client-win64-shipping|wuthering|b1-win64-shipping|eldenring|cyberpunk2077|gta5|gtav|narakabladepoint|deltaforce|crossfire|rainbowsix|fortnite|monsterhunter|palworld|hades|hollow_knight|balatro|slaythespire|stardew|terraria|factorio|civilization|pubg|cod|mw2|mw3|bf2042|destiny2|warframe|helldivers|deadbydaylight|escapefromtarkov|rustclient|dayz|ark|arma3|readyornot|sekiro|darksouls|witcher3|baldursgate|bg3|diablo|pathofexile|wow|ffxiv|minecraft|roblox|osu|wegame|steamwebhelper|riotclient)'
    $gameTitleRe = '(valorant|无畏契约|counter-strike|cs2|apex legends|英雄联盟|绝地求生|pubg|守望先锋|原神|崩坏：星穹铁道|鸣潮|黑神话|永劫无间|三角洲行动|穿越火线|和平精英|王者荣耀|反恐精英|艾尔登法环|赛博朋克|steam|epic games)'

    $scene = 'work'
    if ($pLow -match $gameProcRe -or $tLow -match $gameTitleRe) {
      $scene = 'game'
    } elseif ($pLow -match $mediaProcRe -or $tLow -match $mediaTitleRe) {
      $scene = 'media'
    } elseif ($isFs -and $pLow -ne '' -and ($pLow -notmatch $nonGameRe)) {
      # Unrecognized fullscreen app (likely a standalone DirectX/Vulkan/Unity/Unreal game!)
      $scene = 'game'
    }

    $meetProcRe  = '^(wemeetapp|zoom|ms-teams|teams|feishumeeting|dingtalkmeeting|webex|voovmeeting|tencentmeeting|gotomeeting|obs64|livehime)$'
    $meetTitleRe = '(腾讯会议|zoom meeting|microsoft teams|飞书会议|钉钉会议|正在共享屏幕|screen sharing|幻灯片放映|slide show)'
    $isMeeting   = ($pLow -match $meetProcRe) -or ($tLow -match $meetTitleRe) -or ($isFs -and ($pLow -in @('powerpnt', 'wpp')))

    $res.proc = $procName
    $res.title = $title
    $res.fullscreen = $isFs
    $res.scene = $scene
    $res.sig = "$procName|$title"
    $res.meeting = $isMeeting
  } catch {}
  return $res
}

# Read watchMode (smart | reactive | game | interval) + intervalSec + meetingDnd
function Get-WatchConfig {
  $mode = 'smart'
  $iv = 60
  $mDnd = $true
  if (Test-Path $cfgFile) {
    try {
      $raw = Read-AllTextShared $cfgFile
      if ($raw) {
        $j = $raw | ConvertFrom-Json
        if ($null -ne $j.intervalSec) {
          $parsedIv = [int]$j.intervalSec
          if ($parsedIv -ge 10 -and $parsedIv -le 600) { $iv = $parsedIv }
        }
        if ($j.watchMode -in @('smart', 'reactive', 'game', 'interval')) {
          $mode = [string]$j.watchMode
        } elseif ($null -ne $j.intervalSec) {
          if ([int]$j.intervalSec -eq 0) { $mode = 'reactive' } else { $mode = 'interval' }
        }
        if ($null -ne $j.meetingDnd) { $mDnd = [bool]$j.meetingDnd }
      }
    } catch {}
  }
  return [pscustomobject]@{ watchMode = $mode; intervalSec = $iv; meetingDnd = $mDnd }
}

function Get-SecSinceLastSpoke {
  if (-not (Test-Path $spokeTsFile)) { return 99999.0 }
  try { return ([DateTime]::UtcNow - (Get-Item $spokeTsFile).LastWriteTimeUtc).TotalSeconds }
  catch { return 99999.0 }
}

# Compute perceptual frame diff (0..100 scale) using 32x18 luminance thumbnail (<15ms, zero API cost!)
function Get-FrameDiffScore([string]$curPath, [string]$prevPath) {
  if (-not (Test-Path $curPath)) { return 0.0 }
  if (-not (Test-Path $prevPath)) { return 100.0 }
  $b1 = $null; $b2 = $null; $t1 = $null; $t2 = $null
  try {
    $b1 = [System.Drawing.Image]::FromFile($curPath)
    $b2 = [System.Drawing.Image]::FromFile($prevPath)
    $t1 = New-Object System.Drawing.Bitmap($b1, 32, 18)
    $t2 = New-Object System.Drawing.Bitmap($b2, 32, 18)
    $sum = 0.0
    for ($y = 0; $y -lt 18; $y++) {
      for ($x = 0; $x -lt 32; $x++) {
        $c1 = $t1.GetPixel($x, $y)
        $c2 = $t2.GetPixel($x, $y)
        $l1 = 0.299 * $c1.R + 0.587 * $c1.G + 0.114 * $c1.B
        $l2 = 0.299 * $c2.R + 0.587 * $c2.G + 0.114 * $c2.B
        $sum += [Math]::Abs($l1 - $l2)
      }
    }
    return [math]::Round(($sum / (32 * 18) / 255.0) * 100.0, 2)
  } catch {
    return 100.0
  } finally {
    if ($t1) { $t1.Dispose() }
    if ($t2) { $t2.Dispose() }
    if ($b1) { $b1.Dispose() }
    if ($b2) { $b2.Dispose() }
  }
}

function Get-PetMaskFilter {
  try {
    Ensure-WinProbeType
    [void][PetWinProbe]::SetProcessDpiAwarenessContext([IntPtr](-4))
    $boxes = New-Object System.Collections.ArrayList
    foreach ($t in @('ClaudeWatchPet', 'ClaudeWatch', 'ClaudePetMenu', 'ClaudePetSettings', 'ClaudeWatchAcrylic1', 'ClaudeWatchAcrylic2', 'ClaudeWatchAcrylicSet')) {
      $h = [PetWinProbe]::FindWindow([IntPtr]::Zero, $t)
      if ($h -ne [IntPtr]::Zero -and [PetWinProbe]::IsWindowVisible($h)) {
        $r = New-Object PetWinProbe+RECT
        if ([PetWinProbe]::GetWindowRect($h, [ref]$r)) {
          $x = [Math]::Max(0, $r.Left)
          $y = [Math]::Max(0, $r.Top)
          $w = $r.Right - $x
          $hh = $r.Bottom - $y
          if ($w -gt 12 -and $hh -gt 12) {
            [void]$boxes.Add("drawbox=x=${x}:y=${y}:w=${w}:h=${hh}:color=0x1e1e1e@1:t=fill")
          }
        }
      }
    }
    if ($boxes.Count -gt 0) { return (',' + ($boxes -join ',')) }
  } catch {}
  return ''
}

function Capture-MaskedFrame([string]$targetOut) {
  $ff = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
  if (-not $ff) { return $false }
  $maskVf = Get-PetMaskFilter
  $vf = "hwdownload,format=bgra${maskVf},scale=${Width}:-2"
  & $ff -hide_banner -loglevel error -y -f lavfi -i "ddagrab=0" -frames:v 1 -vf $vf -q:v $Quality $targetOut
  if ($LASTEXITCODE -eq 0 -and (Test-Path $targetOut)) { return $true }
  # Fallback to GDI capture for older ffmpeg builds / GPUs where Desktop Duplication fails
  $vf2 = "format=bgra${maskVf},scale=${Width}:-2"
  & $ff -hide_banner -loglevel error -y -f gdigrab -i desktop -frames:v 1 -vf $vf2 -q:v $Quality $targetOut
  return ($LASTEXITCODE -eq 0 -and (Test-Path $targetOut))
}

function Has-StopInUnread($lines, [int]$pos) {
  if ($lines.Count -le $pos) { return $false }
  for ($i = $pos; $i -lt $lines.Count; $i++) {
    if ($lines[$i].Trim() -eq '[STOP]') { return $true }
  }
  return $false
}

function Has-InstantCmdInUnread($lines, [int]$pos) {
  if ($lines.Count -le $pos) { return $false }
  for ($i = $pos; $i -lt $lines.Count; $i++) {
    $t = $lines[$i].Trim()
    if ($t.StartsWith('/') -or $t.StartsWith('[TOOL:') -or $t.StartsWith('[ATTACH:') -or $t.StartsWith('[REGION:') -or $t -eq '[STOP]') { return $true }
  }
  return $false
}

function Is-UserActivelyTyping {
  if (-not (Test-Path $typingFile)) { return $false }
  try { return (([DateTime]::UtcNow - (Get-Item $typingFile).LastWriteTimeUtc).TotalSeconds -lt 1.2) }
  catch { return $false }
}

function Get-LowCareAlert {
  if (-not (Test-Path $stateFile)) { return '' }
  try {
    if (Test-Path $cfgFile) {
      $cj = (Read-AllTextShared $cfgFile) | ConvertFrom-Json
      if ($null -ne $cj.showStats -and (-not [bool]$cj.showStats)) { return '' }
    }
    if (Test-Path $careTsFile) {
      if (([DateTime]::UtcNow - (Get-Item $careTsFile).LastWriteTimeUtc).TotalMinutes -lt 20) { return '' }
    }
    $sj = (Read-AllTextShared $stateFile) | ConvertFrom-Json
    $m = if ($null -ne $sj.mood) { [int][math]::Round([double]$sj.mood) } else { 80 }
    $h = if ($null -ne $sj.hunger) { [int][math]::Round([double]$sj.hunger) } else { 80 }
    if ($h -lt 20 -or $m -lt 20) {
      [IO.File]::WriteAllText($careTsFile, '1', $utf8)
      return "hunger=$h mood=$m (critically low)"
    }
  } catch {}
  return ''
}

function Compute-TargetWait($wCfg, [string]$scene, [int]$forceW) {
  if ($forceW -gt 0) { return $forceW }
  switch ($wCfg.watchMode) {
    'reactive' { return (Get-Random -Minimum 3600 -Maximum 21601) }
    'game'     { return (Get-Random -Minimum 10 -Maximum 20) }
    'interval' { return [Math]::Max(8, $wCfg.intervalSec - 2) }
    default {
      # 'smart' adaptive companion cadence by detected scene
      switch ($scene) {
        'game'  { return (Get-Random -Minimum 10 -Maximum 20) }
        'media' { return (Get-Random -Minimum 120 -Maximum 210) }
        default { return (Get-Random -Minimum 240 -Maximum 420) }
      }
    }
  }
}

if ($Bubble.Length -gt 0 -and (-not (Test-Path $pauseFile))) {
  for ($i = 0; $i -lt 4; $i++) {
    try { [IO.File]::WriteAllText($bubFile, $Bubble, $utf8); break } catch { Start-Sleep -Milliseconds 25 }
  }
}
if ($SayOnly) { "say-only -> ok"; exit 0 }

$pos = 0
if (Test-Path $posFile) { try { $pos = [int]((Read-AllTextShared $posFile).Trim()) } catch { $pos = 0 } }
$lines = @(Read-LinesShared $inbox)
$agPos = 0
if (Test-Path $agEvPosFile) { try { $agPos = [int]((Read-AllTextShared $agEvPosFile).Trim()) } catch { $agPos = 0 } }
$agLines = @()

# Stealth Pause Gate
while (Test-Path $pauseFile) {
  $lines = @(Read-LinesShared $inbox)
  if (Has-StopInUnread $lines $pos) {
    "mode: stop"; "user: [STOP]"
    [IO.File]::WriteAllText($posFile, [string]$lines.Count, $utf8)
    exit 0
  }
  Start-Sleep -Milliseconds 200
}

$wCfg = Get-WatchConfig
$fgCtx = Get-ForegroundContext
$activeScene = if ($wCfg.watchMode -eq 'game') { 'game' } else { $fgCtx.scene }
$modeTag = $wCfg.watchMode
$careAlert = ''
$lastCarePoll = [DateTime]::UtcNow
$lastScenePoll = [DateTime]::UtcNow
$frameAlreadyCaptured = $false
$diffScore = 100.0
$winChanged = $false

$startTime = Get-Date
$targetWait = Compute-TargetWait $wCfg $activeScene $ForceWait
$deadline = $startTime.AddSeconds($targetWait)
$lastCfgTick = 0
if (Test-Path $cfgFile) { try { $lastCfgTick = (Get-Item $cfgFile).LastWriteTimeUtc.Ticks } catch {} }

while ($true) {
  # 1. Stealth pause gate
  if (Test-Path $pauseFile) {
    while (Test-Path $pauseFile) {
      $lines = @(Read-LinesShared $inbox)
      if (Has-StopInUnread $lines $pos) { break }
      Start-Sleep -Milliseconds 200
    }
    if (Has-StopInUnread $lines $pos) { break }
    $startTime = Get-Date
    $wCfg = Get-WatchConfig
    $fgCtx = Get-ForegroundContext
    $inDnd = ($wCfg.meetingDnd -and $fgCtx.meeting)
    if ($inDnd) {
      try { [IO.File]::WriteAllText($dndFile, 'meeting', $utf8) } catch {}
      $deadline = (Get-Date).AddSeconds(12)
      Start-Sleep -Milliseconds 150
      continue
    } else {
      if (Test-Path $dndFile) { Remove-Item $dndFile -Force -ErrorAction SilentlyContinue }
    }
    $activeScene = if ($wCfg.watchMode -eq 'game') { 'game' } else { $fgCtx.scene }
    $modeTag = $wCfg.watchMode
    $targetWait = Compute-TargetWait $wCfg $activeScene $ForceWait
    $deadline = $startTime.AddSeconds($targetWait)
  }

  # 2. Check user inbox (instant wake!)
  $lines = @(Read-LinesShared $inbox)
  if ($lines.Count -gt $pos) {
    if (Has-InstantCmdInUnread $lines $pos) { $modeTag = 'reactive'; break }
    $burstEnd = (Get-Date).AddMilliseconds(200)
    $maxHold  = (Get-Date).AddMilliseconds(1600)
    $seenCount = $lines.Count
    while ((Get-Date) -lt $maxHold) {
      Start-Sleep -Milliseconds 90
      $lines = @(Read-LinesShared $inbox)
      if (Has-InstantCmdInUnread $lines $pos) { break }
      if ($lines.Count -gt $seenCount) {
        $seenCount = $lines.Count
        $burstEnd = (Get-Date).AddMilliseconds(320)
      } elseif ((Get-Date) -ge $burstEnd -and (-not (Is-UserActivelyTyping))) {
        break
      }
    }
    $modeTag = 'reactive'
    break
  }

  # 2b. Check background Agent completion/failure events (instant wake to report to user!)
  $agLines = @(Read-LinesShared $agEvFile)
  if ($agLines.Count -gt $agPos) {
    $modeTag = 'agent-event'
    break
  }

  # 3. Low hunger/mood care alert (only when showStats=true)
  if ($wCfg.watchMode -in @('reactive', 'smart') -and (([DateTime]::UtcNow - $lastCarePoll).TotalSeconds -ge 30)) {
    $lastCarePoll = [DateTime]::UtcNow
    $ca = Get-LowCareAlert
    if ($ca.Length -gt 0) { $careAlert = $ca; $modeTag = 'reactive-care'; break }
  }

  # 4. In 'smart' mode, re-detect foreground scene every 4s so switching into a game speeds up immediately!
  if ($wCfg.watchMode -eq 'smart' -and $ForceWait -le 0 -and (([DateTime]::UtcNow - $lastScenePoll).TotalSeconds -ge 4)) {
    $lastScenePoll = [DateTime]::UtcNow
    $newFg = Get-ForegroundContext
    if ($newFg.scene -ne $activeScene) {
      $activeScene = $newFg.scene
      $fgCtx = $newFg
      $targetWait = Compute-TargetWait $wCfg $activeScene 0
      # If just entered a game, wake fast within ~12s!
      if ($activeScene -eq 'game') {
        $deadline = (Get-Date).AddSeconds((Get-Random -Minimum 10 -Maximum 16))
      } else {
        $deadline = $startTime.AddSeconds($targetWait)
      }
    }
  }

  # 5. Deadline reached -> run zero-cost local gating before waking Claude!
  if ((Get-Date) -ge $deadline) {
    if (Is-UserActivelyTyping) {
      $deadline = (Get-Date).AddSeconds(6)
      Start-Sleep -Milliseconds 150
      continue
    }

    $fgCtx = Get-ForegroundContext
    $inDnd = ($wCfg.meetingDnd -and $fgCtx.meeting)
    if ($inDnd) {
      try { [IO.File]::WriteAllText($dndFile, 'meeting', $utf8) } catch {}
      $deadline = (Get-Date).AddSeconds(12)
      Start-Sleep -Milliseconds 150
      continue
    } else {
      if (Test-Path $dndFile) { Remove-Item $dndFile -Force -ErrorAction SilentlyContinue }
    }
    $activeScene = if ($wCfg.watchMode -eq 'game') { 'game' } else { $fgCtx.scene }

    if ($wCfg.watchMode -eq 'reactive' -and $ForceWait -le 0) {
      $modeTag = 'reactive-idle'
      break
    }

    # Cooldown check (prevent chatter spam after pet just spoke)
    $sinceSpoke = Get-SecSinceLastSpoke
    $cooldown = switch ($activeScene) {
      'game'  { 12 }
      'media' { 140 }
      default { if ($wCfg.watchMode -eq 'interval') { [Math]::Max(15, $wCfg.intervalSec - 3) } else { 240 } }
    }
    if ($ForceWait -le 0 -and $sinceSpoke -lt $cooldown) {
      $deadline = (Get-Date).AddSeconds([Math]::Max(8, $cooldown - $sinceSpoke + 2))
      continue
    }

    # Zero-cost local frame capture + pixel-diff gating (never burns API tokens when screen is static!)
    if (-not $SkipCapture) {
      $okCap = Capture-MaskedFrame $Out
      if ($okCap) {
        $prevSig = if (Test-Path $prevWinFile) { (Read-AllTextShared $prevWinFile).Trim() } else { '' }
        $winChanged = ($fgCtx.sig -ne '' -and $fgCtx.sig -ne $prevSig)
        $diffScore = Get-FrameDiffScore $Out $prevFrame

        $minDiff = switch ($wCfg.watchMode) {
          'game'     { 0.5 }
          'interval' { 2.8 }
          default {
            switch ($activeScene) {
              'game'  { 0.5 }
              'media' { 4.2 }
              default { 3.6 }
            }
          }
        }

        # If screen barely changed AND foreground app did not change (unless very quiet > 18min in smart work mode)
        $longQuietOverride = ($wCfg.watchMode -eq 'smart' -and $activeScene -eq 'work' -and $sinceSpoke -ge 1080)
        if ((-not $winChanged) -and ($diffScore -lt $minDiff) -and (-not $longQuietOverride)) {
          # Local skip: zero API cost, zero spam!
          $startTime = Get-Date
          $targetWait = Compute-TargetWait $wCfg $activeScene 0
          $deadline = $startTime.AddSeconds($targetWait)
          continue
        }

        $frameAlreadyCaptured = $true
        try { Copy-Item $Out $prevFrame -Force -ErrorAction SilentlyContinue } catch {}
        try { [IO.File]::WriteAllText($prevWinFile, $fgCtx.sig, $utf8) } catch {}
      }
    }

    $modeTag = if ($wCfg.watchMode -eq 'game' -or ($wCfg.watchMode -eq 'smart' -and $activeScene -eq 'game')) {
      'game'
    } elseif ($wCfg.watchMode -eq 'smart') {
      "smart-$activeScene"
    } else {
      'interval'
    }
    break
  }

  Start-Sleep -Milliseconds 100

  # 6. Live reload config.json changes (mode/interval switched in Settings)
  if (Test-Path $cfgFile) {
    try {
      $ct = (Get-Item $cfgFile).LastWriteTimeUtc.Ticks
      if ($ct -ne $lastCfgTick) {
        $lastCfgTick = $ct
        $wCfg = Get-WatchConfig
        $fgCtx = Get-ForegroundContext
        $activeScene = if ($wCfg.watchMode -eq 'game') { 'game' } else { $fgCtx.scene }
        $modeTag = $wCfg.watchMode
        if ($ForceWait -le 0) {
          $startTime = Get-Date
          $targetWait = Compute-TargetWait $wCfg $activeScene 0
          $deadline = $startTime.AddSeconds($targetWait)
        }
      }
    } catch {}
  }
}

if (Has-StopInUnread $lines $pos) {
  "mode: stop"
  for ($i = $pos; $i -lt $lines.Count; $i++) { "user: $($lines[$i])" }
  [IO.File]::WriteAllText($posFile, [string]$lines.Count, $utf8)
  exit 0
}

if ($modeTag -eq 'agent-event' -and $agLines.Count -gt $agPos) {
  "mode: agent-event"
  for ($i = $agPos; $i -lt $agLines.Count; $i++) { "agent_event: $($agLines[$i])" }
  [IO.File]::WriteAllText($agEvPosFile, [string]$agLines.Count, $utf8)
  exit 0
}

# Skip screen capture if purely a slash command, clipboard tool, local file drop, or HD region crop (saves ~350ms!)
$firstUnread = if ($lines.Count -gt $pos) { $lines[$pos].Trim() } else { '' }
$pureSlash   = $firstUnread.StartsWith('/')
$skipFullCap = $pureSlash -or $firstUnread.StartsWith('[TOOL:CLIP]') -or $firstUnread.StartsWith('[REGION:') -or $firstUnread.StartsWith('[ATTACH:')
if (-not $SkipCapture -and (-not $skipFullCap)) {
  if (-not $frameAlreadyCaptured) {
    $okCap = Capture-MaskedFrame $Out
    if ($okCap) {
      $fgCtx = Get-ForegroundContext
      try { Copy-Item $Out $prevFrame -Force -ErrorAction SilentlyContinue } catch {}
      try { [IO.File]::WriteAllText($prevWinFile, $fgCtx.sig, $utf8) } catch {}
    }
  }
  if (Test-Path $Out) {
    "capture -> $Out ($((Get-Item $Out).Length) bytes)"
  }
}

"mode: $modeTag"
"scene: $activeScene"
"diff: $diffScore"
if ($fgCtx.proc) { "active: $($fgCtx.proc):$($fgCtx.title)" }
$sysAudioFile = Join-Path $PSScriptRoot 'sys_audio.txt'
if (Test-Path $sysAudioFile) {
  try {
    if (([DateTime]::UtcNow - (Get-Item $sysAudioFile).LastWriteTimeUtc).TotalSeconds -lt 60) {
      $sa = ((Read-AllTextShared $sysAudioFile) -replace "`r?`n", ' | ').Trim()
      if ($sa.Length -gt 0) { "sysaudio: $sa" }
    }
  } catch {}
}
if ($careAlert) { "care: $careAlert" }
if ($lines.Count -gt $pos) {
  for ($i = $pos; $i -lt $lines.Count; $i++) { "user: $($lines[$i])" }
  [IO.File]::WriteAllText($posFile, [string]$lines.Count, $utf8)
}
$wins = Get-Process | Where-Object {
  $_.MainWindowTitle -and ($_.MainWindowTitle -notin @('ClaudeWatch', 'ClaudeWatchPet', 'ClaudePetMenu', 'ClaudePet Backend'))
} | Sort-Object MainWindowTitle -Unique |
  Select-Object -First 8 | ForEach-Object { "$($_.ProcessName):$($_.MainWindowTitle)" }
"windows: $($wins -join ' | ')"
