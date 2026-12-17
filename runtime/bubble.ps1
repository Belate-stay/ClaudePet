param(
  [string]$TextFile = (Join-Path $PSScriptRoot 'bubble.txt'),
  [string]$InboxFile = (Join-Path $PSScriptRoot 'inbox.txt'),
  [string]$ConfigFile = (Join-Path $PSScriptRoot 'config.json'),
  [string]$LogFile = (Join-Path $PSScriptRoot 'bubble.log'),
  [int]$IdleExitSec = 0,
  [switch]$Unlocked,
  [switch]$ShowSettings,
  [switch]$ShowWardrobe,
  [switch]$ShowFeed,
  [switch]$ShowTools,
  [switch]$ShowSessions,
  [switch]$ShowVoiceTab,
  [switch]$ShowAgentTab,
  [switch]$ShowAboutTab,
  [switch]$ShowAgents,
  [switch]$AllowCapture
)

$script:TextFile       = $TextFile
$script:InboxFile      = $InboxFile
$script:ConfigFile     = $ConfigFile
$script:LogFile        = $LogFile
$script:StatusFile     = Join-Path $PSScriptRoot 'status.txt'
$script:UiCmdFile      = Join-Path $PSScriptRoot 'ui_cmd.txt'
$script:AgentsFile     = Join-Path $PSScriptRoot 'agents.json'
$script:TelemetryFile  = Join-Path $PSScriptRoot 'telemetry.json'
$script:DndFile        = Join-Path $PSScriptRoot 'dnd.flag'
$script:VoiceCmdFile   = Join-Path $PSScriptRoot 'voice_cmd.txt'
$script:VoiceStateFile = Join-Path $PSScriptRoot 'voice_state.txt'
$script:SpeakTsFile    = Join-Path $PSScriptRoot 'speaking.ts'
$script:StateFile      = Join-Path $PSScriptRoot 'pet_state.json'
$script:PauseFile    = Join-Path $PSScriptRoot 'paused.flag'
$script:TypingFile   = Join-Path $PSScriptRoot 'typing.ts'
$script:BackendFile  = Join-Path $PSScriptRoot 'backend.json'
$script:SessionsDir  = ''
$script:IdleExitSec  = $IdleExitSec
$script:AppVersion   = 'v0.23.2'
$script:RepoUrl      = 'https://github.com/Belate-stay/ClaudePet'
$script:ReleaseApi   = 'https://api.github.com/repos/Belate-stay/ClaudePet/releases/latest'
$script:allowCapture = [bool]$AllowCapture
$script:utf8NoBom    = New-Object System.Text.UTF8Encoding($false)
$script:invCulture   = [System.Globalization.CultureInfo]::InvariantCulture

function Log([string]$m) {
  try { [IO.File]::AppendAllText($script:LogFile, ("{0:HH:mm:ss.fff} {1}`r`n" -f (Get-Date), $m), $script:utf8NoBom) } catch {}
}

function Read-TextShared([string]$path) {
  if (-not (Test-Path $path)) { return '' }
  for ($attempt = 0; $attempt -lt 4; $attempt++) {
    $fs = $null; $sr = $null
    try {
      $fs = New-Object System.IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
      return $sr.ReadToEnd()
    } catch { Start-Sleep -Milliseconds 25 }
    finally { if ($sr) { $sr.Dispose() } elseif ($fs) { $fs.Dispose() } }
  }
  return $null
}

try {
  Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing
  Add-Type @'
using System;
using System.Runtime.InteropServices;

public class Win32Pet {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [StructLayout(LayoutKind.Sequential)] public struct ACCENT_POLICY { public int AccentState, AccentFlags, GradientColor, AnimationId; }
  [StructLayout(LayoutKind.Sequential)] public struct WCADATA { public int Attribute; public IntPtr Data; public int SizeOfData; }

  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
  [DllImport("user32.dll")] public static extern int SetWindowCompositionAttribute(IntPtr hwnd, ref WCADATA data);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int index);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int index, int value);
  [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
  [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT lpPoint);
  [DllImport("user32.dll", SetLastError = true)] public static extern bool SetWindowDisplayAffinity(IntPtr hWnd, uint dwAffinity);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr hIcon);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

  public static void ApplyNativeAcrylic(IntPtr hwnd, int abgrTint) {
    if (hwnd == IntPtr.Zero) return;
    int ex = GetWindowLong(hwnd, -20);
    SetWindowLong(hwnd, -20, ex | 0x80 | 0x20 | 0x08000000);
    int corner = 2; // DWMWCP_ROUND (Win11 native rounded corners)
    DwmSetWindowAttribute(hwnd, 33, ref corner, 4);
    int borderNone = unchecked((int)0xFFFFFFFE);
    DwmSetWindowAttribute(hwnd, 34, ref borderNone, 4);
    var accent = new ACCENT_POLICY {
      AccentState = 4, // ACCENT_ENABLE_ACRYLICBLURBEHIND
      AccentFlags = 2,
      GradientColor = abgrTint,
      AnimationId = 0
    };
    int sz = Marshal.SizeOf(accent);
    IntPtr ptr = Marshal.AllocHGlobal(sz);
    try {
      Marshal.StructureToPtr(accent, ptr, false);
      var data = new WCADATA { Attribute = 19, Data = ptr, SizeOfData = sz };
      SetWindowCompositionAttribute(hwnd, ref data);
    } finally { Marshal.FreeHGlobal(ptr); }
  }

  public static void PlaceDirectlyBehind(IntPtr backdropHwnd, IntPtr frontHwnd) {
    if (backdropHwnd == IntPtr.Zero || frontHwnd == IntPtr.Zero) return;
    // SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE|SWP_SHOWWINDOW = 0x0053
    SetWindowPos(backdropHwnd, frontHwnd, 0, 0, 0, 0, 0x0053);
  }

  public static void KeepTopmost(IntPtr hWnd) {
    if (hWnd == IntPtr.Zero) return;
    // HWND_TOPMOST = -1, SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE|SWP_SHOWWINDOW = 0x0053
    SetWindowPos(hWnd, new IntPtr(-1), 0, 0, 0, 0, 0x0053);
  }

  public static void ForceForeground(IntPtr hWnd) {
    IntPtr fg = GetForegroundWindow();
    uint pid;
    uint fgThread = GetWindowThreadProcessId(fg, out pid);
    uint cur = GetCurrentThreadId();
    bool attached = false;
    if (fgThread != cur && fgThread != 0) { attached = AttachThreadInput(cur, fgThread, true); }
    BringWindowToTop(hWnd);
    SetForegroundWindow(hWnd);
    if (attached) { AttachThreadInput(cur, fgThread, false); }
  }
}
'@
} catch {
  Log "ERR add-type: $($_.Exception.Message)"
  throw
}

# ---- Verified Fonts (including bundled LXGW WenKai) ----
$script:fonts      = New-Object System.Collections.ArrayList
$script:fontNames  = @{}
$script:fontObjMap = @{}

$lxgwCandidates = @(
  (Join-Path $PSScriptRoot 'fonts\LXGWWenKaiGBLite-Regular.ttf')
)
foreach ($lp in $lxgwCandidates) {
  if (Test-Path $lp) {
    try {
      $firstFam = ([System.Windows.Media.Fonts]::GetFontFamilies($lp)) | Select-Object -First 1
      if ($null -ne $firstFam) {
        [void]$script:fonts.Add('LXGW WenKai')
        $script:fontNames['LXGW WenKai'] = '霞鹜文楷'
        $script:fontObjMap['LXGW WenKai'] = $firstFam
        Log "loaded local font LXGW WenKai from $lp"
        break
      }
    } catch {}
  }
}

$installedSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($fam in [System.Windows.Media.Fonts]::SystemFontFamilies) { [void]$installedSet.Add($fam.Source) }
foreach ($fc in @(
  @{ id = 'Microsoft YaHei UI'; name = '微软雅黑' },
  @{ id = 'Noto Sans SC';       name = '思源黑体' },
  @{ id = 'Noto Serif SC';      name = '思源宋体' },
  @{ id = 'DengXian';           name = '等线' },
  @{ id = 'KaiTi';              name = '楷体' },
  @{ id = 'YouYuan';            name = '幼圆' },
  @{ id = 'SimSun';             name = '宋体' },
  @{ id = 'STXingkai';          name = '华文行楷' },
  @{ id = 'SimHei';             name = '黑体' }
)) {
  if ($installedSet.Contains($fc.id)) {
    [void]$script:fonts.Add($fc.id)
    $script:fontNames[$fc.id] = $fc.name
    $script:fontObjMap[$fc.id] = New-Object System.Windows.Media.FontFamily -ArgumentList $fc.id
  }
}
if ($script:fonts.Count -eq 0) {
  [void]$script:fonts.Add('Microsoft YaHei UI')
  $script:fontNames['Microsoft YaHei UI'] = '微软雅黑'
  $script:fontObjMap['Microsoft YaHei UI'] = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
}

function Get-FontFamilyObj([string]$id) {
  if ($script:fontObjMap.ContainsKey($id)) { return $script:fontObjMap[$id] }
  return $script:fontObjMap[$script:fonts[0]]
}

# ---- Load & Validate Config ----
$script:cfg = @{
  fontSize      = 15
  fontFamily    = $script:fonts[0]
  textColor     = 'auto'
  style           = 'bubble'
  theme           = 'auto'
  acrylic         = $false
  holdSec         = 10
  watchMode     = 'smart'
  intervalSec   = 60
  backendMode   = 'tray'
  showReasoning   = $true
  showStats       = $true
  showTelemetry   = $true
  meetingDnd      = $true
  petScale        = 1.0
  petActivity     = 'normal'
  ttsEnabled      = $false
  ttsVoice        = 'yaoyao'
  micEnabled      = $true
  micHotkey       = 'rctrl'
  sysAudioEnabled = $false
  multiAgent      = $false
  maxAgents       = 3
  outfit          = 'classic'
  model         = ''
  effort        = ''
  workDir       = ''
  petX          = $null
  petY          = $null
}
$cfgDirty = $false
$hadWatchMode = $false
if (Test-Path $ConfigFile) {
  try {
    $rawCfg = Read-TextShared $ConfigFile
    if ($rawCfg) {
      $j = $rawCfg | ConvertFrom-Json
      if ($null -ne $j.watchMode) { $hadWatchMode = $true }
      foreach ($k in @($script:cfg.Keys)) {
        $v = $j.$k
        if ($null -ne $v) { $script:cfg[$k] = $v }
      }
    }
  } catch {}
}
if (-not $hadWatchMode) { $script:cfg.watchMode = 'smart'; $cfgDirty = $true }
if ([string]$script:cfg.watchMode -notin @('smart', 'reactive', 'game', 'interval')) { $script:cfg.watchMode = 'smart'; $cfgDirty = $true }
if (-not $script:fonts.Contains([string]$script:cfg.fontFamily)) { $script:cfg.fontFamily = $script:fonts[0]; $cfgDirty = $true }
if ([string]$script:cfg.textColor -in @('#F5F5F7', '#FFFFFF', '')) { $script:cfg.textColor = 'auto'; $cfgDirty = $true }
$script:cfg.fontSize      = [Math]::Max(12, [Math]::Min(36, [int]$script:cfg.fontSize))
$script:cfg.holdSec       = [Math]::Max(3,  [Math]::Min(60, [int]$script:cfg.holdSec))
$script:cfg.showReasoning   = [bool]$script:cfg.showReasoning
$script:cfg.showStats       = [bool]$script:cfg.showStats
$script:cfg.showTelemetry   = [bool]$script:cfg.showTelemetry
$script:cfg.meetingDnd      = [bool]$script:cfg.meetingDnd
$psVal = [double]$script:cfg.petScale
if ($psVal -lt 0.75 -or $psVal -gt 1.35) { $script:cfg.petScale = 1.0; $cfgDirty = $true } else { $script:cfg.petScale = $psVal }
if ([string]$script:cfg.petActivity -notin @('quiet', 'normal', 'lively')) { $script:cfg.petActivity = 'normal'; $cfgDirty = $true }
$script:cfg.acrylic         = [bool]$script:cfg.acrylic
$script:cfg.ttsEnabled      = [bool]$script:cfg.ttsEnabled
$script:cfg.micEnabled      = [bool]$script:cfg.micEnabled
$script:cfg.sysAudioEnabled = [bool]$script:cfg.sysAudioEnabled
$script:cfg.multiAgent      = [bool]$script:cfg.multiAgent
$maVal = [int]$script:cfg.maxAgents
if ($maVal -lt 1 -or $maVal -gt 5) { $script:cfg.maxAgents = 3; $cfgDirty = $true } else { $script:cfg.maxAgents = $maVal }
if ([string]$script:cfg.ttsVoice  -notin @('yaoyao', 'huihui', 'kangkang')) { $script:cfg.ttsVoice  = 'yaoyao'; $cfgDirty = $true }
if ([string]$script:cfg.micHotkey -notin @('rctrl', 'f4', 'altv'))          { $script:cfg.micHotkey = 'rctrl';  $cfgDirty = $true }
$ivVal = [int]$script:cfg.intervalSec
if ($ivVal -lt 15 -or $ivVal -gt 600) { $script:cfg.intervalSec = 60; $cfgDirty = $true }
if ([string]$script:cfg.style -notin @('bubble', 'lyrics')) { $script:cfg.style = 'bubble'; $cfgDirty = $true }
if ([string]$script:cfg.theme -notin @('auto', 'light', 'dark')) { $script:cfg.theme = 'auto'; $cfgDirty = $true }
if ([string]$script:cfg.backendMode -notin @('tray', 'window')) { $script:cfg.backendMode = 'tray'; $cfgDirty = $true }
# ---- 12 Outfits Catalog (2 Pages x 6) & 12 Foods Catalog (2 Pages x 6) ----
$script:outfitCatalog = @(
  @{ id = 'classic';   name = '经典原版';   desc = '纯粹珊瑚小人';         emoji = '🧡'; cost = 0;   anim = 'hop';           page = 0 },
  @{ id = 'gentleman'; name = '绅士礼帽';   desc = '礼帽+领结+白手套';     emoji = '🎩'; cost = 0;   anim = 'dress_up';      page = 0 },
  @{ id = 'cyber';     name = '极客潮人';   desc = '耳机+墨镜+潮鞋';       emoji = '🎧'; cost = 45;  anim = 'music_groove';  page = 0 },
  @{ id = 'winter';    name = '暖冬绒帽';   desc = '绒帽+围巾+雪地靴';     emoji = '🧣'; cost = 65;  anim = 'shy_blush';     page = 0 },
  @{ id = 'royal';     name = '皇冠披风';   desc = '金冠+披风+红宝权杖';   emoji = '👑'; cost = 120; anim = 'super_jump';    page = 0 },
  @{ id = 'wizard';    name = '星辰法师';   desc = '星帽+晶球法杖+星阵';   emoji = '🧙'; cost = 160; anim = 'outfit_wizard'; page = 0 },
  @{ id = 'neko';      name = '软萌猫耳';   desc = '猫耳+肉垫白爪+鱼干';   emoji = '🐱'; cost = 90;  anim = 'outfit_neko';   page = 1 },
  @{ id = 'chef';      name = '中华小当家'; desc = '发光厨帽+黄金锅铲';    emoji = '👨‍🍳'; cost = 135; anim = 'outfit_chef';   page = 1 },
  @{ id = 'astro';     name = '星际宇航';   desc = '星环头盔+推进焰靴';    emoji = '🧑‍🚀'; cost = 190; anim = 'outfit_astro';  page = 1 },
  @{ id = 'ninja';     name = '暗影忍者';   desc = '写轮眼+双苦无+瞬身';   emoji = '🥷'; cost = 240; anim = 'outfit_ninja';  page = 1 },
  @{ id = 'pirate';    name = '鎏金海盗王'; desc = '羽冠船帽+金钩+金币雨'; emoji = '🏴‍☠️'; cost = 300; anim = 'outfit_pirate'; page = 1 },
  @{ id = 'mecha';     name = '传说高达';   desc = '双光翼+光剑+喷焰核';   emoji = '🤖'; cost = 380; anim = 'outfit_mecha';  page = 1 }
)
$script:validOutfitIds = @($script:outfitCatalog | ForEach-Object { $_.id })

$script:foodCatalog = @(
  @{ emoji = '🍙'; name = '三角饭团';   hunger = 22; mood = 6;  cost = 10; anim = 'eat';        fx = '经典充饥';   page = 0 },
  @{ emoji = '🍓'; name = '甜心草莓';   hunger = 14; mood = 12; cost = 12; anim = 'eat_sweet';  fx = '脸红冒爱心'; page = 0 },
  @{ emoji = '🍪'; name = '黄油曲奇';   hunger = 18; mood = 10; cost = 15; anim = 'eat';        fx = '咔嚓掉星屑'; page = 0 },
  @{ emoji = '🧋'; name = '波霸奶茶';   hunger = 16; mood = 14; cost = 18; anim = 'eat_drink';  fx = '吨吨摇摆';   page = 0 },
  @{ emoji = '🍰'; name = '奶油蛋糕';   hunger = 20; mood = 16; cost = 22; anim = 'eat_sweet';  fx = '幸福撒花';   page = 0 },
  @{ emoji = '🍣'; name = '三文鱼寿司'; hunger = 30; mood = 10; cost = 28; anim = 'eat';        fx = '大满足跃起'; page = 0 },
  @{ emoji = '🌶️'; name = '魔鬼辣椒';   hunger = 10; mood = 15; cost = 25; anim = 'eat_spicy';  fx = '喷火狂蹦';   page = 1 },
  @{ emoji = '☕'; name = '浓缩冰美式'; hunger = 8;  mood = 18; cost = 30; anim = 'eat_coffee'; fx = '满血震颤';   page = 1 },
  @{ emoji = '🍦'; name = '彩虹冰淇淋'; hunger = 15; mood = 20; cost = 35; anim = 'eat_cold';   fx = '冰爽打哆嗦'; page = 1 },
  @{ emoji = '🍭'; name = '跳跳星糖';   hunger = 12; mood = 24; cost = 42; anim = 'eat_bounce'; fx = '连环360°跳'; page = 1 },
  @{ emoji = '🍜'; name = '深夜拉面';   hunger = 38; mood = 16; cost = 55; anim = 'eat_warm';   fx = '热气超治愈'; page = 1 },
  @{ emoji = '🍱'; name = '黄金龙虾饭'; hunger = 55; mood = 30; cost = 80; anim = 'eat_feast';  fx = '金光加冕';   page = 1 }
)

if ([string]$script:cfg.outfit -notin $script:validOutfitIds) { $script:cfg.outfit = 'classic'; $cfgDirty = $true }

function Save-Cfg {
  try { [IO.File]::WriteAllText($script:ConfigFile, ($script:cfg | ConvertTo-Json), $script:utf8NoBom) } catch {}
}
if ($cfgDirty) { Save-Cfg }

function Resolve-DefaultWorkDir {
  $w = [string]$script:cfg.workDir
  if ($w -and (Test-Path -LiteralPath $w -PathType Container)) { return (Resolve-Path -LiteralPath $w).Path }
  try { $d = [Environment]::GetFolderPath('Desktop'); if ($d -and (Test-Path -LiteralPath $d -PathType Container)) { return $d } } catch {}
  return $env:USERPROFILE
}
$script:SessionsDir = Join-Path $env:USERPROFILE ('.claude\projects\' + ((Resolve-DefaultWorkDir) -replace '[:\\/]', '-'))

# ---- Pet Mood, Hunger, Online-Time Currency & Unlocked Outfits State ----
$script:petState = @{
  mood            = 84.0
  hunger          = 78.0
  lastFarewellIdx = -1
  totalOnlineSec  = 0.0
  timeBalanceSec  = 900.0   # 15 min starter gift so new economy can be tried immediately!
  unlockedOutfits = [System.Collections.ArrayList]@('classic', 'gentleman')
}
$hadTimeBalance = $false
if (Test-Path $script:StateFile) {
  try {
    $rs = Read-TextShared $script:StateFile
    if ($rs) {
      $sj = $rs | ConvertFrom-Json
      if ($null -ne $sj.mood)            { $script:petState.mood            = [Math]::Max(0.0, [Math]::Min(100.0, [double]$sj.mood)) }
      if ($null -ne $sj.hunger)          { $script:petState.hunger          = [Math]::Max(0.0, [Math]::Min(100.0, [double]$sj.hunger)) }
      if ($null -ne $sj.lastFarewellIdx) { $script:petState.lastFarewellIdx = [int]$sj.lastFarewellIdx }
      if ($null -ne $sj.totalOnlineSec)  { $script:petState.totalOnlineSec  = [Math]::Max(0.0, [double]$sj.totalOnlineSec) }
      if ($null -ne $sj.timeBalanceSec)  { $script:petState.timeBalanceSec  = [Math]::Max(0.0, [double]$sj.timeBalanceSec); $hadTimeBalance = $true }
      if ($null -ne $sj.unlockedOutfits) {
        $uList = New-Object System.Collections.ArrayList
        foreach ($uid in @($sj.unlockedOutfits)) {
          $s = [string]$uid
          if ($s -and (-not $uList.Contains($s))) { [void]$uList.Add($s) }
        }
        foreach ($freeId in @('classic', 'gentleman')) {
          if (-not $uList.Contains($freeId)) { [void]$uList.Add($freeId) }
        }
        $script:petState.unlockedOutfits = $uList
      }
    }
  } catch {}
}
# Ensure classic & gentleman are always unlocked; if current outfit is unowned, reset to classic
if (-not $script:petState.unlockedOutfits.Contains([string]$script:cfg.outfit)) {
  $script:cfg.outfit = 'classic'; Save-Cfg
}

function Get-TimeBalanceMin { return [int][math]::Floor([double]$script:petState.timeBalanceSec / 60.0) }
function Format-DurationZh([double]$sec) {
  $s = [int][math]::Floor([Math]::Max(0.0, $sec))
  $h = [int][math]::Floor($s / 3600)
  $m = [int][math]::Floor(($s % 3600) / 60)
  if ($h -gt 0) { return "${h}小时${m}分" }
  if ($m -gt 0) { return "${m}分钟" }
  return "${s}秒"
}
function Test-OutfitUnlocked([string]$id) {
  return $script:petState.unlockedOutfits.Contains($id)
}
function Spend-TimeMinutes([int]$mins) {
  if ($mins -le 0) { return $true }
  $needSec = $mins * 60.0
  if ([double]$script:petState.timeBalanceSec -lt $needSec) { return $false }
  $script:petState.timeBalanceSec = [Math]::Max(0.0, [double]$script:petState.timeBalanceSec - $needSec)
  Save-PetState
  return $true
}
function Save-PetState {
  try {
    $obj = @{
      mood            = [math]::Round($script:petState.mood, 1)
      hunger          = [math]::Round($script:petState.hunger, 1)
      lastFarewellIdx = [int]$script:petState.lastFarewellIdx
      totalOnlineSec  = [math]::Round($script:petState.totalOnlineSec, 1)
      timeBalanceSec  = [math]::Round($script:petState.timeBalanceSec, 1)
      unlockedOutfits = @($script:petState.unlockedOutfits)
      ts              = (Get-Date).ToString('o')
    } | ConvertTo-Json
    [IO.File]::WriteAllText($script:StateFile, $obj, $script:utf8NoBom)
  } catch {}
}
if (-not $hadTimeBalance) { Save-PetState }
function Add-PetStats([double]$dMood, [double]$dHunger) {
  $script:petState.mood   = [Math]::Max(0.0, [Math]::Min(100.0, $script:petState.mood + $dMood))
  $script:petState.hunger = [Math]::Max(0.0, [Math]::Min(100.0, $script:petState.hunger + $dHunger))
  Save-PetState
  Update-StatDisplays
}

function Get-SystemIsLight {
  try {
    $reg = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop
    if ($null -ne $reg.AppsUseLightTheme) { return ([int]$reg.AppsUseLightTheme -eq 1) }
  } catch {}
  return $false
}
function Resolve-IsLight {
  $th = [string]$script:cfg.theme
  if ($th -eq 'light') { return $true }
  if ($th -eq 'dark')  { return $false }
  return (Get-SystemIsLight)
}

function Get-BackendMeta {
  if (-not (Test-Path $script:BackendFile)) { return $null }
  try { $raw = Read-TextShared $script:BackendFile; if ($raw) { return ($raw | ConvertFrom-Json) } } catch {}
  return $null
}
function Apply-BackendVisibility {
  $meta = Get-BackendMeta
  if ($null -eq $meta -or $null -eq $meta.hwnd) { return }
  try {
    $h = [IntPtr][int64]$meta.hwnd
    if ($h -ne [IntPtr]::Zero -and [Win32Pet]::IsWindow($h)) {
      if ([string]$script:cfg.backendMode -eq 'window') { [void][Win32Pet]::ShowWindow($h, 5); [Win32Pet]::ForceForeground($h) }
      else { [void][Win32Pet]::ShowWindow($h, 0) }
    }
  } catch {}
}

# ---- XAML Definitions (Apple / Fluent 2 Borderless Elevated Glass + iOS Tactile Spring Controls) ----
[xml]$petXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ClaudeWatchPet" AllowDrop="True"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False"
        ResizeMode="NoResize" SizeToContent="WidthAndHeight">
  <Canvas x:Name="PetCanvas" Width="172" Height="162" Background="{x:Null}" AllowDrop="True"/>
</Window>
"@

[xml]$menuXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ClaudePetMenu"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType"
        RenderOptions.ClearTypeHint="Enabled" UseLayoutRounding="True" SnapsToDevicePixels="True"
        ResizeMode="NoResize" SizeToContent="WidthAndHeight">
  <Window.Resources>
    <Style x:Key="MenuBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Padding" Value="12,6.5"/>
      <Setter Property="HorizontalContentAlignment" Value="Left"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#1ED77757"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions>
                  <BeginStoryboard>
                    <Storyboard>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.96" Duration="0:0:0.08"/>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.96" Duration="0:0:0.08"/>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.EnterActions>
                <Trigger.ExitActions>
                  <BeginStoryboard>
                    <Storyboard>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.22" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.22" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.ExitActions>
                <Setter TargetName="bd" Property="Background" Value="#32D77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <!-- Borderless floating glass menu: shadow decoupled onto sibling backdrop for 100% native DirectWrite ClearType! -->
  <Grid x:Name="MenuCard" Margin="20,16,20,24" Width="154" RenderTransformOrigin="0.5,0.15">
    <Grid.RenderTransform>
      <TransformGroup>
        <ScaleTransform x:Name="MenuScale" ScaleX="1" ScaleY="1"/>
        <TranslateTransform x:Name="MenuMove" X="0" Y="0"/>
      </TransformGroup>
    </Grid.RenderTransform>
    <Border x:Name="MenuShadowBg" CornerRadius="13" Background="#FFFAF6F0" IsHitTestVisible="False">
      <Border.Effect>
        <DropShadowEffect x:Name="MenuShadow" BlurRadius="28" ShadowDepth="8" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Quality"/>
      </Border.Effect>
    </Border>
    <Border x:Name="MenuSurface" CornerRadius="13" Background="#FFFAF6F0" BorderThickness="1" Padding="5,6" RenderOptions.ClearTypeHint="Enabled">
    <StackPanel>
      <Border x:Name="MnuStatsWrap" CornerRadius="8" Background="#1284694D" Padding="9,5" Margin="3,1,3,5">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>
          <TextBlock x:Name="MnuMoodTxt"   Grid.Column="0" Text="♥ 84" FontSize="11.5" FontWeight="SemiBold" Foreground="#D77757" FontFamily="Microsoft YaHei UI" HorizontalAlignment="Left"/>
          <TextBlock x:Name="MnuHungerTxt" Grid.Column="1" Text="🍙 78" FontSize="11.5" FontWeight="SemiBold" Foreground="#C88832" FontFamily="Microsoft YaHei UI" HorizontalAlignment="Right"/>
        </Grid>
      </Border>
      <Border x:Name="MnuTelWrap" CornerRadius="8" Background="#1084694D" Padding="9,4.5" Margin="3,0,3,5" ToolTip="当前上下文占用比例与 API 剩余余额">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>
          <TextBlock x:Name="MnuCtxTxt" Grid.Column="0" Text="📊 0%" FontSize="11" FontWeight="SemiBold" Foreground="#48B872" FontFamily="Microsoft YaHei UI" HorizontalAlignment="Left"/>
          <TextBlock x:Name="MnuBalTxt" Grid.Column="1" Text="💰 --" FontSize="11" FontWeight="SemiBold" Foreground="#C45A38" FontFamily="Microsoft YaHei UI" HorizontalAlignment="Right"/>
        </Grid>
      </Border>
      <!-- Quick 3-mode switcher pill bar -->
      <Border x:Name="MnuModeBar" CornerRadius="8" Background="#1084694D" Padding="2.5" Margin="3,0,3,5">
        <UniformGrid Columns="3">
          <Button x:Name="MnuModeSmart"    Tag="smart"    Content="智能" FontSize="11" Padding="0,3.5" HorizontalContentAlignment="Center" Style="{StaticResource MenuBtn}"/>
          <Button x:Name="MnuModeReactive" Tag="reactive" Content="响应" FontSize="11" Padding="0,3.5" HorizontalContentAlignment="Center" Style="{StaticResource MenuBtn}"/>
          <Button x:Name="MnuModeGame"     Tag="game"     Content="游戏" FontSize="11" Padding="0,3.5" HorizontalContentAlignment="Center" Style="{StaticResource MenuBtn}"/>
        </UniformGrid>
      </Border>
      <Button x:Name="MnuReply"    Content="💬  回复" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuSessions" Content="🗂  对话" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuAgents"   Content="⚡  任务" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuTools"    Content="🧰  工具" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuSnip"     Content="✂  框选识图" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuFeed"     Content="🍙  投喂" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuWardrobe" Content="👔  换装" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuSettings" Content="⚙  设置" Style="{StaticResource MenuBtn}"/>
      <Border x:Name="MnuDiv" Height="1" Background="#1A856D56" Margin="8,4"/>
      <Button x:Name="MnuMuteTts"  Content="🔊  开启播报" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuHide"     Content="🌙  隐身" Style="{StaticResource MenuBtn}"/>
      <Button x:Name="MnuQuit"     Content="✕  退出" Style="{StaticResource MenuBtn}"/>
    </StackPanel>
    </Border>
  </Grid>
</Window>
"@

[xml]$bubXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ClaudeWatch"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType"
        RenderOptions.ClearTypeHint="Enabled" UseLayoutRounding="True" SnapsToDevicePixels="True"
        ResizeMode="NoResize" SizeToContent="WidthAndHeight">
  <Window.Resources>
    <Style x:Key="SlimThumb" TargetType="Thumb">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Thumb">
            <Border x:Name="th" Background="#488A7560" CornerRadius="3" Margin="1,2"/>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="th" Property="Background" Value="#88D77757"/></Trigger>
              <Trigger Property="IsDragging" Value="True"><Setter TargetName="th" Property="Background" Value="#CCD77757"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/>
      <Setter Property="MinWidth" Value="6"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.Thumb><Thumb Style="{StaticResource SlimThumb}"/></Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Fluent 2 Pill Button with iOS Tactile Spring Press -->
    <Style x:Key="PillBtn" TargetType="Button">
      <Setter Property="Background" Value="#1284694D"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Padding" Value="11,5.5"/>
      <Setter Property="Margin" Value="2.5,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="7" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <Grid>
                <Border x:Name="ov" Background="Transparent" CornerRadius="7"/>
                <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="ov" Property="Background" Value="#1AD77757"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions>
                  <BeginStoryboard>
                    <Storyboard>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.95" Duration="0:0:0.08"/>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.95" Duration="0:0:0.08"/>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.EnterActions>
                <Trigger.ExitActions>
                  <BeginStoryboard>
                    <Storyboard>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.25" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                      <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.25" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.ExitActions>
                <Setter TargetName="ov" Property="Background" Value="#30D77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Borderless Segmented Tab Button -->
    <Style x:Key="TabBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#8A7D70"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Padding" Value="0,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8.5" Padding="{TemplateBinding Padding}" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions>
                  <BeginStoryboard><Storyboard>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.96" Duration="0:0:0.07"/>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.96" Duration="0:0:0.07"/>
                  </Storyboard></BeginStoryboard>
                </Trigger.EnterActions>
                <Trigger.ExitActions>
                  <BeginStoryboard><Storyboard>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.2" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.2" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  </Storyboard></BeginStoryboard>
                </Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Fluent 2 Elevated Grid Card Button with 1px Hairline Border & Tactile Spring -->
    <Style x:Key="GridCardBtn" TargetType="Button">
      <Setter Property="Background" Value="#FAFFFFFF"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="BorderBrush" Value="#14000000"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="11,9"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8.5" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <Grid>
                <Border x:Name="ov" Background="Transparent" CornerRadius="8"/>
                <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Stretch" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="ov" Property="Background" Value="#1AD77757"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions>
                  <BeginStoryboard><Storyboard>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.96" Duration="0:0:0.08"/>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.96" Duration="0:0:0.08"/>
                  </Storyboard></BeginStoryboard>
                </Trigger.EnterActions>
                <Trigger.ExitActions>
                  <BeginStoryboard><Storyboard>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.25" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                    <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.25" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  </Storyboard></BeginStoryboard>
                </Trigger.ExitActions>
                <Setter TargetName="ov" Property="Background" Value="#2ED77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="StepBtn" TargetType="Button">
      <Setter Property="Background" Value="#1484694D"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="14.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Width" Value="26"/>
      <Setter Property="Height" Value="24"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="7.5" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <Grid>
                <Border x:Name="ov" Background="Transparent" CornerRadius="7.5"/>
                <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ov" Property="Background" Value="#20D77757"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.9" Duration="0:0:0.07"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.9" Duration="0:0:0.07"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.3" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.3" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
                <Setter TargetName="ov" Property="Background" Value="#36D77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SendBtn" TargetType="Button">
      <Setter Property="Background" Value="#D77757"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Padding" Value="13,5.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="9.5" Padding="{TemplateBinding Padding}" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#E38566"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.93" Duration="0:0:0.07"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.93" Duration="0:0:0.07"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.3" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.3" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
                <Setter TargetName="bd" Property="Background" Value="#C06143"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Subtle Minimal Icon Button (for Bubble Close 'x' and Chat Top-Right Collapse Chevron) -->
    <Style x:Key="GhostIconBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Opacity" Value="0.42"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="10" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter Property="Opacity" Value="0.95"/>
                <Setter TargetName="bd" Property="Background" Value="#1E84694D"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.88" Duration="0:0:0.07"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.88" Duration="0:0:0.07"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.18"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.18"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
                <Setter TargetName="bd" Property="Background" Value="#32D77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SwatchBtn" TargetType="Button">
      <Setter Property="Width" Value="21"/>
      <Setter Property="Height" Value="21"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Width="21" Height="21" CornerRadius="10.5" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1.14" Duration="0:0:0.14"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1.14" Duration="0:0:0.14"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.16"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.16"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SecTitle" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#7A6A5C"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Margin" Value="2,0,0,6"/>
    </Style>
    <Style x:Key="HintText" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#9B8C7D"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Margin" Value="2,4,0,0"/>
    </Style>
  </Window.Resources>

  <!-- Generous outer canvas margin gives deep floating shadows plenty of room without ever clipping -->
  <StackPanel x:Name="Root" Margin="28,22,28,30" Background="{x:Null}">

    <!-- 0. Watch-Mode Minimal Single-Line Live Reasoning Pill (shadow decoupled for crisp ClearType!) -->
    <Grid x:Name="LiveStatusCard" Visibility="Collapsed" HorizontalAlignment="Center" MaxWidth="340" Margin="0,0,0,4">
      <Border x:Name="LiveStatusShadowBg" CornerRadius="11" Background="#FFFAF6F0" IsHitTestVisible="False">
        <Border.Effect>
          <DropShadowEffect x:Name="LiveStatusShadow" BlurRadius="22" ShadowDepth="6" Direction="270" Opacity="0.18" Color="#24190F" RenderingBias="Quality"/>
        </Border.Effect>
      </Border>
      <Border x:Name="LiveStatusSurface" CornerRadius="11" Background="#FFFAF6F0" BorderThickness="1" Padding="12,6" RenderOptions.ClearTypeHint="Enabled">
        <StackPanel Orientation="Horizontal">
          <Ellipse x:Name="LiveStatusDot" Width="6.5" Height="6.5" Fill="#D77757" Margin="0,0,8,0" VerticalAlignment="Center"/>
          <TextBlock x:Name="LiveStatusTxt" Text="💭 思考中…" FontSize="12" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI"
                     Foreground="#2C221B" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis" MaxWidth="296" VerticalAlignment="Center"/>
        </StackPanel>
      </Border>
    </Grid>

    <!-- 1. Single Comic Speech Bubble Host (borderless elevated + top-right subtle 'x' close!) -->
    <Grid x:Name="LiveBubbleHost" Visibility="Collapsed" HorizontalAlignment="Center" Cursor="Hand" Background="{x:Null}">
      <Grid x:Name="CardOutgoing" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Bottom"
            IsHitTestVisible="False" RenderTransformOrigin="0.5,0.85">
        <Grid.RenderTransform>
          <TransformGroup>
            <ScaleTransform x:Name="OutScale" ScaleX="1" ScaleY="1"/>
            <TranslateTransform x:Name="OutMove" X="0" Y="0"/>
          </TransformGroup>
        </Grid.RenderTransform>
        <Canvas Width="0" Height="0" HorizontalAlignment="Left" VerticalAlignment="Top" IsHitTestVisible="False">
          <Path x:Name="PathOutgoing" Stretch="None" Fill="#F7FAF6F0" StrokeThickness="0">
            <Path.Effect>
              <DropShadowEffect x:Name="OutShadow" BlurRadius="28" ShadowDepth="8" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Performance"/>
            </Path.Effect>
          </Path>
        </Canvas>
        <Border x:Name="PadOutgoing" HorizontalAlignment="Left" VerticalAlignment="Top" Background="Transparent" Padding="18,12,30,24" MaxWidth="410" MinWidth="92" RenderOptions.ClearTypeHint="Enabled">
          <TextBlock x:Name="TxtOutgoing" Foreground="#2C221B" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" FontSize="15" TextWrapping="Wrap" Text=""/>
        </Border>
      </Grid>

      <Grid x:Name="CardCurrent" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Bottom"
            RenderTransformOrigin="0.5,0.85">
        <Grid.RenderTransform>
          <TransformGroup>
            <ScaleTransform x:Name="CurScale" ScaleX="1" ScaleY="1"/>
            <TranslateTransform x:Name="CurMove" X="0" Y="0"/>
          </TransformGroup>
        </Grid.RenderTransform>
        <Canvas Width="0" Height="0" HorizontalAlignment="Left" VerticalAlignment="Top" IsHitTestVisible="False">
          <Path x:Name="PathCurrent" Stretch="None" Fill="#F7FAF6F0" StrokeThickness="0">
            <Path.Effect>
              <DropShadowEffect x:Name="CurShadow" BlurRadius="28" ShadowDepth="8" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Performance"/>
            </Path.Effect>
          </Path>
        </Canvas>
        <Border x:Name="PadCurrent" HorizontalAlignment="Left" VerticalAlignment="Top" Background="#01000000" Padding="18,12,30,24" MaxWidth="410" MinWidth="92" RenderOptions.ClearTypeHint="Enabled">
          <TextBlock x:Name="TxtCurrent" Foreground="#2C221B" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" FontSize="15" TextWrapping="Wrap" Text=""/>
        </Border>
        <!-- Subtle top-right Copy + Close controls on Comic Bubble -->
        <StackPanel x:Name="BubbleTopBtns" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,7,8,0">
          <Button x:Name="BtnBubbleCopy" Width="20" Height="20" Margin="0,0,2,0" Opacity="0" Style="{StaticResource GhostIconBtn}" ToolTip="一键复制回复">
            <Path x:Name="BubCopyPath" Data="M 3.2,3.2 L 8.2,3.2 L 8.2,9.2 L 3.2,9.2 Z M 1.2,6.8 L 1.2,1.2 L 6.2,1.2"
                  Stroke="#7A6A5C" StrokeThickness="1.25" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
          </Button>
          <Button x:Name="BtnBubbleClose" Width="20" Height="20" Style="{StaticResource GhostIconBtn}" ToolTip="关闭气泡">
            <Path x:Name="CloseXPath" Data="M 1.5,1.5 L 7.5,7.5 M 7.5,1.5 L 1.5,7.5" Stroke="#7A6A5C" StrokeThickness="1.45" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
          </Button>
        </StackPanel>
      </Grid>
    </Grid>

    <!-- 2. Chat Drawer (NO bottom bar! Crisp top-right upward chevron + inline thinking inside LogPanel!) -->
    <Grid x:Name="ChatDrawer" Visibility="Collapsed" HorizontalAlignment="Center" Width="408" RenderTransformOrigin="0.5,0.08">
      <Grid.RenderTransform>
        <TransformGroup>
          <ScaleTransform x:Name="DrawerScale" ScaleX="1" ScaleY="1"/>
          <TranslateTransform x:Name="DrawerMove" X="0" Y="0"/>
        </TransformGroup>
      </Grid.RenderTransform>

      <StackPanel>
        <!-- Unified Borderless Elevated Log Card (shadow decoupled onto sibling backdrop for razor-sharp ClearType!) -->
        <Grid x:Name="LogCard" Visibility="Collapsed" Margin="0,0,0,8">
          <Border x:Name="LogShadowBg" CornerRadius="15" Background="#FFFAF6F0" IsHitTestVisible="False">
            <Border.Effect>
              <DropShadowEffect x:Name="LogShadow" BlurRadius="30" ShadowDepth="9" Direction="270" Opacity="0.19" Color="#24190F" RenderingBias="Quality"/>
            </Border.Effect>
          </Border>
          <Border x:Name="LogSurface" CornerRadius="15" Background="#FFFAF6F0" BorderThickness="1" Padding="15,9,9,11" RenderOptions.ClearTypeHint="Enabled">
          <StackPanel>
            <Border x:Name="LogTelBar" BorderThickness="0,0,0,0.6" BorderBrush="#18856D56" Padding="0,0,54,6" Margin="0,0,0,5">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <Border x:Name="CtxBarTrack" Width="36" Height="5" CornerRadius="2.5" Background="#2284694D" VerticalAlignment="Center" Margin="0,0,6,0">
                  <Border x:Name="CtxBarFill" HorizontalAlignment="Left" Width="2" Height="5" CornerRadius="2.5" Background="#48B872"/>
                </Border>
                <TextBlock x:Name="CtxTxt" Text="上下文 0%" FontSize="11" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" Foreground="#7A6A5C" VerticalAlignment="Center"/>
                <TextBlock x:Name="TelSep" Text=" · " FontSize="11" FontFamily="Microsoft YaHei UI" Foreground="#9B8C7D" VerticalAlignment="Center"/>
                <Button x:Name="BtnBalRefresh" Background="Transparent" BorderThickness="0" Padding="3,1" Cursor="Hand" FocusVisualStyle="{x:Null}" VerticalAlignment="Center" ToolTip="点击立即刷新 API 余额">
                  <Button.Template>
                    <ControlTemplate TargetType="Button">
                      <Border x:Name="bd" Background="Transparent" CornerRadius="5" Padding="{TemplateBinding Padding}">
                        <ContentPresenter VerticalAlignment="Center"/>
                      </Border>
                      <ControlTemplate.Triggers>
                        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#1AD77757"/></Trigger>
                      </ControlTemplate.Triggers>
                    </ControlTemplate>
                  </Button.Template>
                  <TextBlock x:Name="BalTxt" Text="余额 --" FontSize="11" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" Foreground="#C45A38"/>
                </Button>
              </StackPanel>
            </Border>
            <ScrollViewer x:Name="LogScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" MaxHeight="212" Padding="0,0,6,0" Focusable="False" RenderOptions.ClearTypeHint="Enabled">
              <StackPanel x:Name="LogPanel" RenderOptions.ClearTypeHint="Enabled"/>
            </ScrollViewer>
          </StackPanel>
          </Border>
        </Grid>

        <!-- Borderless Elevated Chat Input Card (shadow decoupled for razor-sharp ClearType!) -->
        <Grid x:Name="InputCard">
          <Border x:Name="InputShadowBg" CornerRadius="13" Background="#FFF8F3EC" IsHitTestVisible="False">
            <Border.Effect>
              <DropShadowEffect x:Name="InputShadow" BlurRadius="28" ShadowDepth="8" Direction="270" Opacity="0.18" Color="#24190F" RenderingBias="Quality"/>
            </Border.Effect>
          </Border>
          <Border x:Name="InputSurface" CornerRadius="13" Background="#FFF8F3EC" BorderThickness="1" Padding="13,7,7,7" RenderOptions.ClearTypeHint="Enabled">
          <StackPanel>
            <Border x:Name="InputTelBar" Visibility="Collapsed" BorderThickness="0,0,0,0.6" BorderBrush="#14856D56" Padding="1,0,2,4.5" Margin="0,0,0,5">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <Border x:Name="InCtxBarTrack" Width="32" Height="4.5" CornerRadius="2.2" Background="#2284694D" VerticalAlignment="Center" Margin="0,0,6,0">
                  <Border x:Name="InCtxBarFill" HorizontalAlignment="Left" Width="2" Height="4.5" CornerRadius="2.2" Background="#48B872"/>
                </Border>
                <TextBlock x:Name="InCtxTxt" Text="上下文 0%" FontSize="10.5" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" Foreground="#7A6A5C" VerticalAlignment="Center"/>
                <TextBlock x:Name="InTelSep" Text=" · " FontSize="10.5" FontFamily="Microsoft YaHei UI" Foreground="#9B8C7D" VerticalAlignment="Center"/>
                <Button x:Name="BtnInBalRefresh" Background="Transparent" BorderThickness="0" Padding="3,0.5" Cursor="Hand" FocusVisualStyle="{x:Null}" VerticalAlignment="Center" ToolTip="点击立即刷新 API 余额">
                  <Button.Template>
                    <ControlTemplate TargetType="Button">
                      <Border x:Name="bd" Background="Transparent" CornerRadius="5" Padding="{TemplateBinding Padding}">
                        <ContentPresenter VerticalAlignment="Center"/>
                      </Border>
                      <ControlTemplate.Triggers>
                        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#1AD77757"/></Trigger>
                      </ControlTemplate.Triggers>
                    </ControlTemplate>
                  </Button.Template>
                  <TextBlock x:Name="InBalTxt" Text="余额 --" FontSize="10.5" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" Foreground="#C45A38"/>
                </Button>
              </StackPanel>
            </Border>
            <Border x:Name="AttachBar" Visibility="Collapsed" CornerRadius="8" Background="#16D77757" Padding="9,4,6,4" Margin="0,0,0,6">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <TextBlock x:Name="AttachTxt" Grid.Column="0" Text="📎 attachment.png" FontSize="11.5" FontWeight="SemiBold" Foreground="#B84A27" FontFamily="Microsoft YaHei UI" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
                <Button x:Name="BtnAttachClear" Grid.Column="1" Width="18" Height="18" Style="{StaticResource GhostIconBtn}" ToolTip="移除附件">
                  <Path x:Name="AttachClearPath" Data="M 1.5,1.5 L 6.5,6.5 M 6.5,1.5 L 1.5,6.5" Stroke="#9B3C1D" StrokeThickness="1.35" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
                </Button>
              </Grid>
            </Border>
            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
              </Grid.ColumnDefinitions>
              <Grid Grid.Column="0" VerticalAlignment="Center">
                <TextBlock x:Name="InputPlaceholder" Text="发消息或输入 / 指令… (Shift+Enter 换行)"
                           Foreground="#9B8C7D" FontFamily="Microsoft YaHei UI" FontSize="13"
                           VerticalAlignment="Center" IsHitTestVisible="False" Margin="2,0,6,0"/>
                <TextBox x:Name="InputBox" Background="Transparent" BorderThickness="0"
                         Foreground="#2C221B" CaretBrush="#D77757" FontFamily="Microsoft YaHei UI" FontSize="14"
                         TextWrapping="Wrap" MaxHeight="82" VerticalScrollBarVisibility="Auto"
                         VerticalContentAlignment="Center" MaxLength="800" Padding="0,2,8,2" FocusVisualStyle="{x:Null}"/>
              </Grid>
              <Button x:Name="BtnTermInline" Grid.Column="1" Width="24" Height="24" Margin="0,0,2,0" VerticalAlignment="Bottom"
                      Style="{StaticResource GhostIconBtn}" ToolTip="在 Claude Code 终端继续此对话" Visibility="Collapsed">
                <Path x:Name="TermInlinePath" Data="M 1.5,2 L 5,5 L 1.5,8 M 6,8.2 L 10.5,8.2" Stroke="#7A6A5C" StrokeThickness="1.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
              </Button>
              <Button x:Name="BtnCollapseInline" Grid.Column="2" Width="24" Height="24" Margin="0,0,2,0" VerticalAlignment="Bottom"
                      Style="{StaticResource GhostIconBtn}" ToolTip="收起 (Esc)" Visibility="Collapsed">
                <Path x:Name="ChevInlinePath" Data="M 1,6.5 L 5.5,2 L 10,6.5" Stroke="#7A6A5C" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
              </Button>
              <Button x:Name="BtnMic" Grid.Column="3" Width="26" Height="26" Margin="0,0,5,0" VerticalAlignment="Bottom"
                      Style="{StaticResource GhostIconBtn}" ToolTip="按住说话 / 单击开始录音">
                <Path x:Name="MicPath" Data="M 5.5,1 A 2.2,2.2 0 0 1 7.7,3.2 L 7.7,6.8 A 2.2,2.2 0 0 1 3.3,6.8 L 3.3,3.2 A 2.2,2.2 0 0 1 5.5,1 Z M 1.4,6.4 A 4.1,4.1 0 0 0 9.6,6.4 M 5.5,10.5 L 5.5,12.5 M 3.5,12.5 L 7.5,12.5"
                      Stroke="#7A6A5C" StrokeThickness="1.45" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
              </Button>
              <Button x:Name="BtnSend" Grid.Column="4" Content="发送" VerticalAlignment="Bottom" Style="{StaticResource SendBtn}"/>
            </Grid>
          </StackPanel>
          </Border>
        </Grid>

        <!-- Slash Command '/' Autocomplete Floating Card -->
        <Grid x:Name="SlashPopup" Visibility="Collapsed" Margin="0,7,0,0" RenderTransformOrigin="0.5,0">
          <Grid.RenderTransform><TranslateTransform x:Name="SlashMove" X="0" Y="0"/></Grid.RenderTransform>
          <Border x:Name="SlashShadowBg" CornerRadius="13" Background="#FFFAF6F0" IsHitTestVisible="False">
            <Border.Effect>
              <DropShadowEffect x:Name="SlashShadow" BlurRadius="26" ShadowDepth="8" Direction="270" Opacity="0.18" Color="#24190F" RenderingBias="Quality"/>
            </Border.Effect>
          </Border>
          <Border x:Name="SlashSurface" CornerRadius="13" Background="#FFFAF6F0" BorderThickness="1" Padding="6,6" RenderOptions.ClearTypeHint="Enabled">
            <StackPanel x:Name="SlashList"/>
          </Border>
        </Grid>
      </StackPanel>

      <!-- Top-Right Micro Controls: Jump to Claude Terminal (>_) + Collapse Upward Chevron (^) -->
      <StackPanel x:Name="ChatTopBtns" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,8,9,0">
        <Button x:Name="BtnTermTop" Width="24" Height="24" Margin="0,0,2,0"
                Style="{StaticResource GhostIconBtn}" ToolTip="在 Claude Code 终端继续此对话">
          <Path x:Name="TermTopPath" Data="M 1.5,2 L 5,5 L 1.5,8 M 6,8.2 L 10.5,8.2" Stroke="#7A6A5C" StrokeThickness="1.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
        </Button>
        <Button x:Name="BtnCollapseTop" Width="24" Height="24"
                Style="{StaticResource GhostIconBtn}" ToolTip="收起 (Esc)">
          <Path x:Name="ChevTopPath" Data="M 1,6.5 L 5.5,2 L 10,6.5" Stroke="#7A6A5C" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
        </Button>
      </StackPanel>
    </Grid>

    <!-- 3. Fluent 2 Multi-Agent Task Manager Panel -->
    <Grid x:Name="AgentsPanel" Visibility="Collapsed" HorizontalAlignment="Center" Width="416" RenderTransformOrigin="0.5,0.12">
      <Grid.RenderTransform>
        <TransformGroup>
          <ScaleTransform x:Name="AgentsScale" ScaleX="1" ScaleY="1"/>
          <TranslateTransform x:Name="AgentsMove" X="0" Y="0"/>
        </TransformGroup>
      </Grid.RenderTransform>
      <Border x:Name="AgentsShadowBg" CornerRadius="12" Background="#FFF5F2EE" IsHitTestVisible="False">
        <Border.Effect>
          <DropShadowEffect x:Name="AgentsShadow" BlurRadius="32" ShadowDepth="10" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Quality"/>
        </Border.Effect>
      </Border>
      <Border x:Name="AgentsSurface" CornerRadius="12" Background="#FFF5F2EE" BorderThickness="1" Padding="18,15" RenderOptions.ClearTypeHint="Enabled">
      <StackPanel>
        <Grid Margin="0,0,0,4">
          <TextBlock x:Name="AgentsTitle" Text="⚡  后台 Agent 任务" FontSize="15" FontWeight="Bold" FontFamily="Microsoft YaHei UI" Foreground="#2C221B" VerticalAlignment="Center"/>
          <Button x:Name="BtnAgentsClearDone" Content="清理已结束" Style="{StaticResource PillBtn}" HorizontalAlignment="Right" Margin="0" Padding="10,4" FontSize="11.5"/>
        </Grid>
        <TextBlock x:Name="AgentsSub" Text="多 Agent 管家已关闭 · 可在设置中开启" FontSize="11.5" FontFamily="Microsoft YaHei UI" Foreground="#8C7D6E" Margin="1,0,0,10"/>
        <ScrollViewer x:Name="AgentsScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" MaxHeight="256" Padding="0,0,4,0" Margin="0,0,0,10">
          <StackPanel x:Name="AgentsList"/>
        </ScrollViewer>
        <Grid>
          <Button x:Name="BtnAgentsOpenSet" Content="⚙ 多 Agent 设置" Style="{StaticResource PillBtn}" HorizontalAlignment="Left" Margin="0" Padding="11,5"/>
          <Button x:Name="BtnAgentsClose"   Content="收起" Style="{StaticResource PillBtn}" HorizontalAlignment="Right" Margin="0" Padding="14,5"/>
        </Grid>
      </StackPanel>
      </Border>
    </Grid>

    <!-- 4. Fluent 2 Quick Tools Panel (翻译 / 总结 / 解释 / 润色 / 查错 / 提取) -->
    <Grid x:Name="ToolsPanel" Visibility="Collapsed" HorizontalAlignment="Center" Width="382" RenderTransformOrigin="0.5,0.12">
      <Grid.RenderTransform>
        <TransformGroup>
          <ScaleTransform x:Name="ToolsScale" ScaleX="1" ScaleY="1"/>
          <TranslateTransform x:Name="ToolsMove" X="0" Y="0"/>
        </TransformGroup>
      </Grid.RenderTransform>
      <Border x:Name="ToolsShadowBg" CornerRadius="12" Background="#FFF5F2EE" IsHitTestVisible="False">
        <Border.Effect>
          <DropShadowEffect x:Name="ToolsShadow" BlurRadius="32" ShadowDepth="10" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Quality"/>
        </Border.Effect>
      </Border>
      <Border x:Name="ToolsSurface" CornerRadius="12" Background="#FFF5F2EE" BorderThickness="1" Padding="18,15" RenderOptions.ClearTypeHint="Enabled">
      <StackPanel>
        <Grid Margin="0,0,0,10">
          <TextBlock x:Name="ToolsTitle" Text="🧰  快捷工具" FontSize="15" FontWeight="Bold" FontFamily="Microsoft YaHei UI" Foreground="#2C221B" VerticalAlignment="Center"/>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
            <Button x:Name="BtnSrcClip"   Content="剪贴板" Style="{StaticResource PillBtn}" Margin="0,0,4,0" Padding="9,3.5" FontSize="11.5"/>
            <Button x:Name="BtnSrcScreen" Content="当前屏幕" Style="{StaticResource PillBtn}" Margin="0"     Padding="9,3.5" FontSize="11.5"/>
          </StackPanel>
        </Grid>
        <Border x:Name="ToolSourceBox" CornerRadius="10" Background="#1084694D" Padding="11,7" Margin="0,0,0,10">
          <TextBlock x:Name="ToolSourceTxt" Text="剪贴板为空，将自动分析当前屏幕内容" FontSize="12" FontFamily="Microsoft YaHei UI"
                     Foreground="#7A6A5C" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
        </Border>
        <UniformGrid Columns="2" Margin="0,0,0,10">
          <Button x:Name="ToolTranslate" Tag="翻译|请精准自然地翻译以下内容（英文译为中文，中文译为地道英文），只给译文" Style="{StaticResource GridCardBtn}" Margin="0,0,8,8">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="🌐" FontSize="17" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <StackPanel>
                <TextBlock Text="翻译" FontSize="13" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI"/>
                <TextBlock Text="中英互译精准直出" FontSize="10.5" Opacity="0.7" FontFamily="Microsoft YaHei UI"/>
              </StackPanel>
            </StackPanel>
          </Button>
          <Button x:Name="ToolSummarize" Tag="总结|请用简洁清晰的中文概括核心要点" Style="{StaticResource GridCardBtn}" Margin="0,0,0,8">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="📝" FontSize="17" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <StackPanel>
                <TextBlock Text="总结" FontSize="13" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI"/>
                <TextBlock Text="提炼核心关键信息" FontSize="10.5" Opacity="0.7" FontFamily="Microsoft YaHei UI"/>
              </StackPanel>
            </StackPanel>
          </Button>
          <Button x:Name="ToolExplain" Tag="解释|请用通俗清晰、直奔重点的中文解释含义或原理" Style="{StaticResource GridCardBtn}" Margin="0,0,8,8">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="💡" FontSize="17" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <StackPanel>
                <TextBlock Text="解释" FontSize="13" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI"/>
                <TextBlock Text="解读概念、代码或报错" FontSize="10.5" Opacity="0.7" FontFamily="Microsoft YaHei UI"/>
              </StackPanel>
            </StackPanel>
          </Button>
          <Button x:Name="ToolPolish" Tag="润色|请帮我把这段文字润色得更流畅自然专业，直接给改写结果" Style="{StaticResource GridCardBtn}" Margin="0,0,0,8">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="✨" FontSize="17" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <StackPanel>
                <TextBlock Text="润色" FontSize="13" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI"/>
                <TextBlock Text="优化措辞与表达质感" FontSize="10.5" Opacity="0.7" FontFamily="Microsoft YaHei UI"/>
              </StackPanel>
            </StackPanel>
          </Button>
          <Button x:Name="ToolFix" Tag="查错|请快速检查其中的错误、逻辑漏洞或代码 Bug 并给出修正建议" Style="{StaticResource GridCardBtn}" Margin="0,0,8,0">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="🔍" FontSize="17" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <StackPanel>
                <TextBlock Text="查错" FontSize="13" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI"/>
                <TextBlock Text="排查语病与代码问题" FontSize="10.5" Opacity="0.7" FontFamily="Microsoft YaHei UI"/>
              </StackPanel>
            </StackPanel>
          </Button>
          <Button x:Name="ToolExtract" Tag="提取|请提取其中的关键数据、结论或待办事项" Style="{StaticResource GridCardBtn}" Margin="0">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="📋" FontSize="17" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <StackPanel>
                <TextBlock Text="提取" FontSize="13" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI"/>
                <TextBlock Text="抓取要点、数据与待办" FontSize="10.5" Opacity="0.7" FontFamily="Microsoft YaHei UI"/>
              </StackPanel>
            </StackPanel>
          </Button>
        </UniformGrid>
        <Grid>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Left">
            <Button x:Name="BtnToolSnip"     Content="✂ 框选识图" Style="{StaticResource PillBtn}" Margin="0,0,6,0" Padding="10,5" ToolTip="快捷键 Ctrl+Alt+S"/>
            <Button x:Name="BtnToolPomodoro" Content="🍅 25m番茄" Style="{StaticResource PillBtn}" Margin="0" Padding="10,5" ToolTip="开始 25 分钟专注提醒"/>
          </StackPanel>
          <Button x:Name="BtnToolsClose" Content="收起" Style="{StaticResource PillBtn}" HorizontalAlignment="Right" Margin="0" Padding="14,5"/>
        </Grid>
      </StackPanel>
      </Border>
    </Grid>

    <!-- 5. Fluent 2 Sessions (/resume) Switcher Panel -->
    <Grid x:Name="SessionsPanel" Visibility="Collapsed" HorizontalAlignment="Center" Width="386" RenderTransformOrigin="0.5,0.12">
      <Grid.RenderTransform>
        <TransformGroup>
          <ScaleTransform x:Name="SessScale" ScaleX="1" ScaleY="1"/>
          <TranslateTransform x:Name="SessMove" X="0" Y="0"/>
        </TransformGroup>
      </Grid.RenderTransform>
      <Border x:Name="SessShadowBg" CornerRadius="12" Background="#FFF5F2EE" IsHitTestVisible="False">
        <Border.Effect>
          <DropShadowEffect x:Name="SessShadow" BlurRadius="32" ShadowDepth="10" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Quality"/>
        </Border.Effect>
      </Border>
      <Border x:Name="SessSurface" CornerRadius="12" Background="#FFF5F2EE" BorderThickness="1" Padding="18,15" RenderOptions.ClearTypeHint="Enabled">
      <StackPanel>
        <Grid Margin="0,0,0,10">
          <TextBlock x:Name="SessTitle" Text="🗂  切换对话 (/resume)" FontSize="14.5" FontWeight="Bold" FontFamily="Microsoft YaHei UI" Foreground="#2C221B" VerticalAlignment="Center"/>
          <Button x:Name="BtnNewSession" Content="+ 新建对话" Style="{StaticResource PillBtn}" HorizontalAlignment="Right" Margin="0" Padding="10,4"/>
        </Grid>
        <ScrollViewer x:Name="SessScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" MaxHeight="240" Padding="0,0,4,0" Margin="0,0,0,10">
          <StackPanel x:Name="SessList"/>
        </ScrollViewer>
        <Button x:Name="BtnSessClose" Content="收起" Style="{StaticResource PillBtn}" HorizontalAlignment="Right" Margin="0" Padding="14,5"/>
      </StackPanel>
      </Border>
    </Grid>

    <!-- 6. Fluent 2 Paginated Wardrobe Panel (12 Multi-Part Outfits, 2 Pages x 6 + Try-On & Unlock Economy) -->
    <Grid x:Name="WardrobePanel" Visibility="Collapsed" HorizontalAlignment="Center" Width="416" RenderTransformOrigin="0.5,0.12">
      <Grid.RenderTransform>
        <TransformGroup>
          <ScaleTransform x:Name="WardScale" ScaleX="1" ScaleY="1"/>
          <TranslateTransform x:Name="WardMove" X="0" Y="0"/>
        </TransformGroup>
      </Grid.RenderTransform>
      <Border x:Name="WardShadowBg" CornerRadius="12" Background="#FFF5F2EE" IsHitTestVisible="False">
        <Border.Effect>
          <DropShadowEffect x:Name="WardShadow" BlurRadius="32" ShadowDepth="10" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Quality"/>
        </Border.Effect>
      </Border>
      <Border x:Name="WardSurface" CornerRadius="12" Background="#FFF5F2EE" BorderThickness="1" Padding="18,15" RenderOptions.ClearTypeHint="Enabled">
      <StackPanel>
        <Grid Margin="0,0,0,6">
          <TextBlock x:Name="WardTitle" Text="👔  ClaudePet 衣橱" FontSize="15" FontWeight="Bold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#2C221B" VerticalAlignment="Center"/>
          <Border x:Name="WardCoinBadge" CornerRadius="6" Background="#1AD77757" Padding="8,3" HorizontalAlignment="Right" VerticalAlignment="Center" ToolTip="每在线陪伴 1 分钟自动获得 1 时光分">
            <TextBlock x:Name="WardCoinTxt" Text="⏱ 可用 15 分" FontSize="11.5" FontWeight="SemiBold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#9B3C1D"/>
          </Border>
        </Grid>
        <TextBlock x:Name="WardSub" Text="点击任意款式实时试穿，兑换解锁后即可永久穿戴" FontSize="11.5" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" TextWrapping="Wrap" Margin="1,0,0,10"/>
        <UniformGrid x:Name="WardGrid" Columns="2" Margin="0,0,0,10">
          <UniformGrid.RenderTransform><TranslateTransform x:Name="WardPageMove" X="0" Y="0"/></UniformGrid.RenderTransform>
        </UniformGrid>
        <Grid>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Center">
            <Button x:Name="BtnWardPrev" Content="‹" Style="{StaticResource PillBtn}" Margin="0,0,4,0" Padding="9,4" FontWeight="Bold" ToolTip="上一页"/>
            <TextBlock x:Name="WardPageTxt" Text="1 / 2" FontSize="11.5" FontWeight="SemiBold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" VerticalAlignment="Center" Margin="4,0"/>
            <Button x:Name="BtnWardNext" Content="›" Style="{StaticResource PillBtn}" Margin="4,0,0,0" Padding="9,4" FontWeight="Bold" ToolTip="下一页"/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
            <Button x:Name="BtnWardUnlock" Content="🔓 兑换解锁" Style="{StaticResource PillBtn}" Visibility="Collapsed" Margin="0,0,6,0" Padding="12,5"/>
            <Button x:Name="BtnWardClose"  Content="完成换装" Style="{StaticResource PillBtn}" Margin="0" Padding="14,5"/>
          </StackPanel>
        </Grid>
      </StackPanel>
      </Border>
    </Grid>

    <!-- 7. Fluent 2 Paginated Feed Snack Panel (12 Foods, 2 Pages x 6 + Exact 100%-Fill Progress Bars!) -->
    <Grid x:Name="FeedPanel" Visibility="Collapsed" HorizontalAlignment="Center" Width="402" RenderTransformOrigin="0.5,0.12">
      <Grid.RenderTransform>
        <TransformGroup>
          <ScaleTransform x:Name="FeedScale" ScaleX="1" ScaleY="1"/>
          <TranslateTransform x:Name="FeedMove" X="0" Y="0"/>
        </TransformGroup>
      </Grid.RenderTransform>
      <Border x:Name="FeedShadowBg" CornerRadius="12" Background="#FFF5F2EE" IsHitTestVisible="False">
        <Border.Effect>
          <DropShadowEffect x:Name="FeedShadow" BlurRadius="32" ShadowDepth="10" Direction="270" Opacity="0.20" Color="#24190F" RenderingBias="Quality"/>
        </Border.Effect>
      </Border>
      <Border x:Name="FeedSurface" CornerRadius="12" Background="#FFF5F2EE" BorderThickness="1" Padding="18,15" RenderOptions.ClearTypeHint="Enabled">
      <StackPanel>
        <Grid Margin="0,0,0,8">
          <TextBlock x:Name="FeedTitle" Text="🍙  投喂小零食" FontSize="15" FontWeight="Bold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#2C221B" VerticalAlignment="Center"/>
          <Border x:Name="FeedCoinBadge" CornerRadius="6" Background="#1AD77757" Padding="8,3" HorizontalAlignment="Right" VerticalAlignment="Center" ToolTip="每在线陪伴 1 分钟自动获得 1 积分">
            <TextBlock x:Name="FeedCoinTxt" Text="⏱ 可用 15 分" FontSize="11.5" FontWeight="SemiBold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#9B3C1D"/>
          </Border>
        </Grid>
        <Border x:Name="FeedStatsBox" CornerRadius="8.5" Background="#1084694D" Padding="11,8" Margin="0,0,0,8">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
            <StackPanel Grid.Column="0">
              <Grid Margin="0,0,0,4">
                <TextBlock Text="♥ 心情" FontSize="11.5" FontWeight="SemiBold" Foreground="#D77757" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI"/>
                <TextBlock x:Name="FeedMoodVal" Text="84%" FontSize="11.5" FontWeight="SemiBold" Foreground="#D77757" HorizontalAlignment="Right" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI"/>
              </Grid>
              <Border Height="6" CornerRadius="3" Background="#2084694D" ClipToBounds="True">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition x:Name="FeedMoodFillCol" Width="84*"/>
                    <ColumnDefinition x:Name="FeedMoodRestCol" Width="16*"/>
                  </Grid.ColumnDefinitions>
                  <Border x:Name="FeedMoodBar" Grid.Column="0" CornerRadius="3" Background="#D77757"/>
                </Grid>
              </Border>
            </StackPanel>
            <StackPanel Grid.Column="2">
              <Grid Margin="0,0,0,4">
                <TextBlock Text="🍙 饱食" FontSize="11.5" FontWeight="SemiBold" Foreground="#C88832" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI"/>
                <TextBlock x:Name="FeedHungerVal" Text="78%" FontSize="11.5" FontWeight="SemiBold" Foreground="#C88832" HorizontalAlignment="Right" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI"/>
              </Grid>
              <Border Height="6" CornerRadius="3" Background="#2084694D" ClipToBounds="True">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition x:Name="FeedHungerFillCol" Width="78*"/>
                    <ColumnDefinition x:Name="FeedHungerRestCol" Width="22*"/>
                  </Grid.ColumnDefinitions>
                  <Border x:Name="FeedHungerBar" Grid.Column="0" CornerRadius="3" Background="#E09B3D"/>
                </Grid>
              </Border>
            </StackPanel>
          </Grid>
        </Border>
        <TextBlock x:Name="FeedHint" Text="用在线累计时长兑换美食，第 2 页有奇趣特效料理" FontSize="11" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" Margin="1,0,0,8"/>
        <UniformGrid x:Name="FeedGrid" Columns="2" Margin="0,0,0,10">
          <UniformGrid.RenderTransform><TranslateTransform x:Name="FeedPageMove" X="0" Y="0"/></UniformGrid.RenderTransform>
        </UniformGrid>
        <Grid>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Center">
            <Button x:Name="BtnFeedPrev" Content="‹" Style="{StaticResource PillBtn}" Margin="0,0,4,0" Padding="9,4" FontWeight="Bold" ToolTip="上一页"/>
            <TextBlock x:Name="FeedPageTxt" Text="1 / 2" FontSize="11.5" FontWeight="SemiBold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" VerticalAlignment="Center" Margin="4,0"/>
            <Button x:Name="BtnFeedNext" Content="›" Style="{StaticResource PillBtn}" Margin="4,0,0,0" Padding="9,4" FontWeight="Bold" ToolTip="下一页"/>
          </StackPanel>
          <Button x:Name="BtnFeedClose" Content="收起美食袋" Style="{StaticResource PillBtn}" HorizontalAlignment="Right" Margin="0" Padding="14,5"/>
        </Grid>
      </StackPanel>
      </Border>
    </Grid>
  </StackPanel>
</Window>
"@

# ---- Standalone Native Windows 11 Fluent 2 Settings Window ----
[xml]$settingsXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ClaudePetSettings"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType"
        RenderOptions.ClearTypeHint="Enabled" UseLayoutRounding="True" SnapsToDevicePixels="True"
        ResizeMode="NoResize" Width="716" Height="592">
  <Window.Resources>
    <Style x:Key="Win11Thumb" TargetType="Thumb">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Thumb">
            <Border x:Name="th" Background="#408A7560" CornerRadius="3" Margin="1,3"/>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="th" Property="Background" Value="#80D77757"/></Trigger>
              <Trigger Property="IsDragging" Value="True"><Setter TargetName="th" Property="Background" Value="#CCD77757"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/>
      <Setter Property="MinWidth" Value="6"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.Thumb><Thumb Style="{StaticResource Win11Thumb}"/></Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Native Windows 11 NavigationView Item -->
    <Style x:Key="Win11NavBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Height" Value="36"/>
      <Setter Property="Margin" Value="0,0,0,3"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <Grid>
                <Border x:Name="ov" Background="Transparent" CornerRadius="6"/>
                <ContentPresenter HorizontalAlignment="Stretch" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="ov" Property="Background" Value="#0E84694D"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.97" Duration="0:0:0.07"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.97" Duration="0:0:0.07"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.2" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.2" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
                <Setter TargetName="ov" Property="Background" Value="#1A84694D"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- WinUI 3 Fluent 2 Segmented Option Pill -->
    <Style x:Key="Win11Pill" TargetType="Button">
      <Setter Property="Background" Value="#1084694D"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Padding" Value="11,5.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <Grid>
                <Border x:Name="ov" Background="Transparent" CornerRadius="6"/>
                <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ov" Property="Background" Value="#18D77757"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.95" Duration="0:0:0.07"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.95" Duration="0:0:0.07"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.22" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.22" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
                <Setter TargetName="ov" Property="Background" Value="#2ED77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Win11StepBtn" TargetType="Button">
      <Setter Property="Background" Value="#1284694D"/>
      <Setter Property="Foreground" Value="#2C221B"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Microsoft YaHei UI"/>
      <Setter Property="Width" Value="28"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <Grid>
                <Border x:Name="ov" Background="Transparent" CornerRadius="6"/>
                <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ov" Property="Background" Value="#1ED77757"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="0.91" Duration="0:0:0.07"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="0.91" Duration="0:0:0.07"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.18"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.25" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.18"><DoubleAnimation.EasingFunction><BackEase Amplitude="0.25" EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
                <Setter TargetName="ov" Property="Background" Value="#34D77757"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Win11CloseBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Width" Value="32"/>
      <Setter Property="Height" Value="28"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#E0C42B1C"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="#FFA51D13"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Win11Swatch" TargetType="Button">
      <Setter Property="Width" Value="21"/>
      <Setter Property="Height" Value="21"/>
      <Setter Property="Margin" Value="0,0,7,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Width="21" Height="21" CornerRadius="10.5" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform x:Name="sc" ScaleX="1" ScaleY="1"/></Border.RenderTransform>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1.15" Duration="0:0:0.13"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1.15" Duration="0:0:0.13"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.15"/>
                  <DoubleAnimation Storyboard.TargetName="sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.15"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="CardTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Segoe UI Variable Text, Microsoft YaHei UI"/>
      <Setter Property="Foreground" Value="#1E1A17"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Ideal"/>
    </Style>
    <Style x:Key="CardSub" TargetType="TextBlock">
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="FontFamily" Value="Segoe UI Variable Text, Microsoft YaHei UI"/>
      <Setter Property="Foreground" Value="#7A6A5C"/>
      <Setter Property="Margin" Value="0,3,0,0"/>
      <Setter Property="LineHeight" Value="17"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Ideal"/>
    </Style>

    <!-- Native Windows 11 Fluent 2 Animated ToggleSwitch (CheckBox) -->
    <Style x:Key="Win11Toggle" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Foreground" Value="#7A6A5C"/>
      <Setter Property="BorderBrush" Value="#887A6A5C"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Background="Transparent">
              <TextBlock x:Name="stateTxt" Text="关" FontSize="12" FontFamily="Microsoft YaHei UI"
                         Foreground="{TemplateBinding Foreground}" VerticalAlignment="Center" Margin="0,0,9,0"/>
              <Border x:Name="track" Width="40" Height="20" CornerRadius="10"
                      Background="#0D84694D" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1.25">
                <Grid>
                  <Ellipse x:Name="knob" Width="12" Height="12" Fill="{TemplateBinding BorderBrush}"
                           HorizontalAlignment="Left" VerticalAlignment="Center" Margin="3,0,0,0" RenderTransformOrigin="0.5,0.5">
                    <Ellipse.RenderTransform>
                      <TransformGroup>
                        <ScaleTransform x:Name="knobSc" ScaleX="1" ScaleY="1"/>
                        <TranslateTransform x:Name="knobMv" X="0"/>
                      </TransformGroup>
                    </Ellipse.RenderTransform>
                  </Ellipse>
                </Grid>
              </Border>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="knobSc" Storyboard.TargetProperty="ScaleX" To="1.15" Duration="0:0:0.13"/>
                  <DoubleAnimation Storyboard.TargetName="knobSc" Storyboard.TargetProperty="ScaleY" To="1.15" Duration="0:0:0.13"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="knobSc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.14"/>
                  <DoubleAnimation Storyboard.TargetName="knobSc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.14"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="knob" Property="Width" Value="15"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="stateTxt" Property="Text" Value="开"/>
                <Setter TargetName="track" Property="Background" Value="#D77757"/>
                <Setter TargetName="track" Property="BorderBrush" Value="#D77757"/>
                <Setter TargetName="knob" Property="Fill" Value="#FFFFFF"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="knobMv" Storyboard.TargetProperty="X" To="19.5" Duration="0:0:0.19">
                    <DoubleAnimation.EasingFunction><QuarticEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction>
                  </DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="knobMv" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.19">
                    <DoubleAnimation.EasingFunction><QuarticEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction>
                  </DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <!-- Native Win11 Fluent 2 window: shadow strictly on sibling backdrop so ALL text gets 100% real DirectWrite ClearType! -->
  <Grid x:Name="SettingsWinCard" Margin="20,16,20,24" RenderTransformOrigin="0.5,0.45">
    <Grid.RenderTransform>
      <TransformGroup>
        <ScaleTransform x:Name="SetWinScale" ScaleX="1" ScaleY="1"/>
        <TranslateTransform x:Name="SetWinMove" X="0" Y="0"/>
      </TransformGroup>
    </Grid.RenderTransform>
    <Border x:Name="SetWinShadowBg" CornerRadius="9" Background="#FFF5F2EE" IsHitTestVisible="False">
      <Border.Effect>
        <DropShadowEffect x:Name="SetWinShadow" BlurRadius="32" ShadowDepth="10" Direction="270" Opacity="0.22" Color="#1F1710" RenderingBias="Quality"/>
      </Border.Effect>
    </Border>
    <Border x:Name="SetWinSurface" CornerRadius="9" Background="#FFF5F2EE" BorderThickness="1" RenderOptions.ClearTypeHint="Enabled">

    <Grid>
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="172"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>

      <!-- Left Win11 NavigationView Sidebar -->
      <Border x:Name="SetSidebar" Grid.Column="0" CornerRadius="8,0,0,8" Background="#09000000" Padding="11,15,11,13">
        <Grid>
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
          </Grid.RowDefinitions>

          <!-- Brand Lockup with Clean Flat 2D Iconic ClaudePet Emblem (Draggable) -->
          <Grid x:Name="SetDragLeft" Grid.Row="0" Margin="5,2,4,16" Background="Transparent" Cursor="SizeAll">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Viewbox Width="28" Height="23" Margin="0,0,9,0" VerticalAlignment="Center" Stretch="Uniform">
                <Canvas Width="32" Height="26" SnapsToDevicePixels="True">
                  <Rectangle Canvas.Left="4" Canvas.Top="2" Width="24" Height="16" RadiusX="3" RadiusY="3" Fill="#D77757"/>
                  <Rectangle Canvas.Left="1" Canvas.Top="8.5" Width="30" Height="5.5" RadiusX="2" RadiusY="2" Fill="#D77757"/>
                  <Rectangle Canvas.Left="5.5" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                  <Rectangle Canvas.Left="10.8" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                  <Rectangle Canvas.Left="17.7" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                  <Rectangle Canvas.Left="23" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                  <Rectangle Canvas.Left="9.2" Canvas.Top="7" Width="3.4" Height="5.2" RadiusX="1.4" RadiusY="1.4" Fill="#1E1816"/>
                  <Rectangle Canvas.Left="19.4" Canvas.Top="7" Width="3.4" Height="5.2" RadiusX="1.4" RadiusY="1.4" Fill="#1E1816"/>
                </Canvas>
              </Viewbox>
              <StackPanel VerticalAlignment="Center">
                <TextBlock x:Name="SetBrandTitle" Text="ClaudePet" FontSize="14" FontWeight="Bold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#1E1A17"/>
                <TextBlock x:Name="SetBrandSub" Text="v0.23.2 · 桌面管家" FontSize="10.5" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" Margin="0,1,0,0"/>
              </StackPanel>
            </StackPanel>
          </Grid>

          <!-- 6 Win11 Nav Items with 3px Vertical Accent Indicator -->
          <StackPanel Grid.Row="1">
            <Button x:Name="TabLook" Style="{StaticResource Win11NavBtn}">
              <Grid>
                <Border x:Name="NavIndLook" Width="3" Height="16" CornerRadius="1.5" Background="#D77757" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="2,0,0,0" RenderTransformOrigin="0.5,0.5">
                  <Border.RenderTransform><ScaleTransform x:Name="NavIndLookSc" ScaleY="1"/></Border.RenderTransform>
                </Border>
                <StackPanel Orientation="Horizontal" Margin="14,0,8,0" VerticalAlignment="Center">
                  <TextBlock Text="🎨" FontSize="13" Margin="0,0,9,0" VerticalAlignment="Center"/>
                  <TextBlock Text="外观与样式" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Button>
            <Button x:Name="TabChat" Style="{StaticResource Win11NavBtn}">
              <Grid>
                <Border x:Name="NavIndChat" Width="3" Height="16" CornerRadius="1.5" Background="#D77757" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="2,0,0,0" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                  <Border.RenderTransform><ScaleTransform x:Name="NavIndChatSc" ScaleY="1"/></Border.RenderTransform>
                </Border>
                <StackPanel Orientation="Horizontal" Margin="14,0,8,0" VerticalAlignment="Center">
                  <TextBlock Text="💬" FontSize="13" Margin="0,0,9,0" VerticalAlignment="Center"/>
                  <TextBlock Text="陪伴与对话" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Button>
            <Button x:Name="TabVoice" Style="{StaticResource Win11NavBtn}">
              <Grid>
                <Border x:Name="NavIndVoice" Width="3" Height="16" CornerRadius="1.5" Background="#D77757" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="2,0,0,0" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                  <Border.RenderTransform><ScaleTransform x:Name="NavIndVoiceSc" ScaleY="1"/></Border.RenderTransform>
                </Border>
                <StackPanel Orientation="Horizontal" Margin="14,0,8,0" VerticalAlignment="Center">
                  <TextBlock Text="🎙" FontSize="13" Margin="0,0,9,0" VerticalAlignment="Center"/>
                  <TextBlock Text="语音与听音" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Button>
            <Button x:Name="TabAgent" Style="{StaticResource Win11NavBtn}">
              <Grid>
                <Border x:Name="NavIndAgent" Width="3" Height="16" CornerRadius="1.5" Background="#D77757" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="2,0,0,0" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                  <Border.RenderTransform><ScaleTransform x:Name="NavIndAgentSc" ScaleY="1"/></Border.RenderTransform>
                </Border>
                <StackPanel Orientation="Horizontal" Margin="14,0,8,0" VerticalAlignment="Center">
                  <TextBlock Text="⚡" FontSize="13" Margin="0,0,9,0" VerticalAlignment="Center"/>
                  <TextBlock Text="多 Agent 管家" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Button>
            <Button x:Name="TabPet" Style="{StaticResource Win11NavBtn}">
              <Grid>
                <Border x:Name="NavIndPet" Width="3" Height="16" CornerRadius="1.5" Background="#D77757" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="2,0,0,0" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                  <Border.RenderTransform><ScaleTransform x:Name="NavIndPetSc" ScaleY="1"/></Border.RenderTransform>
                </Border>
                <StackPanel Orientation="Horizontal" Margin="14,0,8,0" VerticalAlignment="Center">
                  <TextBlock Text="🐾" FontSize="13" Margin="0,0,9,0" VerticalAlignment="Center"/>
                  <TextBlock Text="桌宠与系统" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Button>
            <Button x:Name="TabAbout" Style="{StaticResource Win11NavBtn}">
              <Grid>
                <Border x:Name="NavIndAbout" Width="3" Height="16" CornerRadius="1.5" Background="#D77757" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="2,0,0,0" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                  <Border.RenderTransform><ScaleTransform x:Name="NavIndAboutSc" ScaleY="1"/></Border.RenderTransform>
                </Border>
                <StackPanel Orientation="Horizontal" Margin="14,0,8,0" VerticalAlignment="Center">
                  <TextBlock Text="ℹ️" FontSize="13" Margin="0,0,9,0" VerticalAlignment="Center"/>
                  <TextBlock Text="关于与更新" VerticalAlignment="Center"/>
                </StackPanel>
              </Grid>
            </Button>
          </StackPanel>

          <!-- Sidebar Footer: Live Telemetry + Stats + GitHub Release Link -->
          <StackPanel Grid.Row="2">
            <Border x:Name="SetTelReadout" CornerRadius="7" Background="#0F84694D" Padding="9,5.5" Margin="2,0,2,5" ToolTip="当前上下文占用与余额 / 会员额度">
              <TextBlock x:Name="SetTelTxt" Text="📊 0% · 💰 --" FontSize="11" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" HorizontalAlignment="Center" TextTrimming="CharacterEllipsis"/>
            </Border>
            <Border x:Name="SetStatsReadout" CornerRadius="7" Background="#0F84694D" Padding="9,5.5" Margin="2,0,2,7">
              <TextBlock x:Name="SetStatsTxt" Text="♥ 84 · 🍙 78 · ⏱ 15分" FontSize="11" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#7A6A5C" HorizontalAlignment="Center" TextTrimming="CharacterEllipsis"/>
            </Border>
            <Button x:Name="BtnSetToChat" Style="{StaticResource Win11Pill}" HorizontalAlignment="Stretch" Padding="8,7" ToolTip="打开 GitHub 开源仓库：Belate-stay/ClaudePet">
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                <Viewbox Width="14" Height="14" Margin="0,0,7,0" VerticalAlignment="Center">
                  <Path x:Name="GhLogoPath" Fill="#2C221B"
                        Data="M12,0.3C5.37,0.3 0,5.67 0,12.3C0,17.6 3.44,22.1 8.21,23.69C8.81,23.8 9.03,23.43 9.03,23.11C9.03,22.83 9.02,22.07 9.01,21.07C5.67,21.8 4.97,19.46 4.97,19.46C4.42,18.07 3.63,17.7 3.63,17.7C2.54,16.95 3.71,16.97 3.71,16.97C4.92,17.05 5.55,18.21 5.55,18.21C6.62,20.05 8.37,19.52 9.06,19.21C9.17,18.43 9.48,17.9 9.82,17.6C7.16,17.3 4.36,16.27 4.36,11.67C4.36,10.36 4.83,9.29 5.59,8.45C5.47,8.15 5.06,6.93 5.71,5.28C5.71,5.28 6.72,4.96 9.01,6.51C9.97,6.24 11.0,6.11 12.02,6.1C13.04,6.11 14.07,6.24 15.03,6.51C17.32,4.96 18.33,5.28 18.33,5.28C18.98,6.93 18.57,8.15 18.45,8.45C19.22,9.29 19.68,10.36 19.68,11.67C19.68,16.28 16.87,17.29 14.2,17.59C14.63,17.96 15.02,18.69 15.02,19.81C15.02,21.41 15.0,22.71 15.0,23.11C15.0,23.43 15.22,23.81 15.83,23.69C20.59,22.1 24.02,17.6 24.02,12.3C24.02,5.67 18.64,0.3 12,0.3Z"/>
                </Viewbox>
                <TextBlock Text="GitHub 发布页" FontSize="12" FontWeight="SemiBold" VerticalAlignment="Center"/>
              </StackPanel>
            </Button>
          </StackPanel>
        </Grid>
      </Border>

      <!-- Right Content Area -->
      <Grid Grid.Column="1">
        <Grid.RowDefinitions>
          <RowDefinition Height="54"/>
          <RowDefinition Height="*"/>
        </Grid.RowDefinitions>

        <!-- Draggable Title Bar + Native Close Button -->
        <Grid x:Name="SetDragTop" Grid.Row="0" Background="Transparent" Margin="20,10,12,0" Cursor="SizeAll">
          <TextBlock x:Name="SetPageHeading" Text="外观与样式" FontSize="18.5" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" Foreground="#1E1A17" VerticalAlignment="Center"/>
          <Button x:Name="BtnSetClose" Style="{StaticResource Win11CloseBtn}" HorizontalAlignment="Right" VerticalAlignment="Top" ToolTip="关闭设置 (Esc)">
            <Path x:Name="SetClosePath" Data="M 1,1 L 10,10 M 10,1 L 1,10" Stroke="#605E5C" StrokeThickness="1.35" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
          </Button>
        </Grid>

        <!-- Single-Column Scrollable WinUI 3 SettingsCard List -->
        <ScrollViewer x:Name="SetScroll" Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="20,4,16,18" RenderOptions.ClearTypeHint="Enabled">
          <Grid x:Name="TabPagesHost" RenderOptions.ClearTypeHint="Enabled">

            <!-- PAGE 1: 外观与样式 (Single-Column SettingsCard Stack) -->
            <StackPanel x:Name="PageLook" Visibility="Visible">
              <StackPanel.RenderTransform><TranslateTransform x:Name="PageLookMove" X="0" Y="0"/></StackPanel.RenderTransform>

              <Border x:Name="SetPreviewBox" CornerRadius="8" Background="#FFFFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,9" RenderOptions.ClearTypeHint="Enabled">
                <TextBlock x:Name="SetPreviewTxt" Text="Claude：霞鹜文楷与原生 Windows 11 质感实时预览" TextWrapping="Wrap" Foreground="#2C221B" FontSize="15" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI"/>
              </Border>

              <Border x:Name="CardTheme" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblTheme" Text="外观主题" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubTheme" Text="跟随 Windows 系统深浅色或手动固定" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnThemeAuto"  Content="自动" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnThemeLight" Content="浅色" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnThemeDark"  Content="深色" Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardAcrylic" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblAcrylic" Text="亚克力磨砂材质" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubAcrylic" Text="启用 Windows 11 原生透明模糊玻璃效果" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglAcrylic" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardStyle" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblStyle" Text="回复气泡样式" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubStyle" Text="切换带尾标的漫画对话框或无底色歌词浮字" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnStyleBubble" Content="漫画气泡" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnStyleLyrics" Content="歌词"     Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardFont" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblFont" Text="显示字体" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubFont" Text="点击切换内置霞鹜文楷与系统常用字体" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <Button x:Name="BtnFont" Grid.Column="1" Content="霞鹜文楷 ▸" Style="{StaticResource Win11Pill}" Padding="13,5.5" VerticalAlignment="Center"/>
                </Grid>
              </Border>

              <Border x:Name="CardFs" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblFs" Text="文字字号" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubFs" Text="同步调节气泡与聊天抽屉正文大小" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnFsMinus" Content="−" Style="{StaticResource Win11StepBtn}"/>
                    <TextBlock x:Name="FsVal" Text="15" Width="38" TextAlignment="Center" Foreground="#1E1A17" FontSize="13.5" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" VerticalAlignment="Center"/>
                    <Button x:Name="BtnFsPlus" Content="+" Style="{StaticResource Win11StepBtn}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardColor" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,2">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblColor" Text="文字颜色" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubColor" Text="默认跟随深浅色主题，也可自定义色调" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="CbAuto" Tag="auto" Style="{StaticResource Win11Swatch}" ToolTip="跟随外观默认">
                      <Button.Background>
                        <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                          <GradientStop Color="#FAF6F0" Offset="0.48"/>
                          <GradientStop Color="#2C221B" Offset="0.52"/>
                        </LinearGradientBrush>
                      </Button.Background>
                    </Button>
                    <Button x:Name="Cb1" Tag="#5A4332" Background="#5A4332" Style="{StaticResource Win11Swatch}" ToolTip="暖棕色"/>
                    <Button x:Name="Cb2" Tag="#D77757" Background="#D77757" Style="{StaticResource Win11Swatch}" ToolTip="珊瑚橙"/>
                    <Button x:Name="Cb3" Tag="#FFE066" Background="#FFE066" Style="{StaticResource Win11Swatch}" ToolTip="暖黄色"/>
                    <Button x:Name="Cb4" Tag="#58C4F6" Background="#58C4F6" Style="{StaticResource Win11Swatch}" ToolTip="天青色"/>
                    <Button x:Name="Cb5" Tag="#EB7FA8" Background="#EB7FA8" Style="{StaticResource Win11Swatch}" ToolTip="樱粉色"/>
                    <Button x:Name="Cb6" Tag="#68C88A" Background="#68C88A" Style="{StaticResource Win11Swatch}" Margin="0" ToolTip="薄荷绿"/>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>

            <!-- PAGE 2: 陪伴与对话 -->
            <StackPanel x:Name="PageChat" Visibility="Collapsed">
              <StackPanel.RenderTransform><TranslateTransform x:Name="PageChatMove" X="0" Y="0"/></StackPanel.RenderTransform>

              <Border x:Name="CardFreq" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,12" Margin="0,0,0,7">
                <StackPanel>
                  <TextBlock x:Name="LblFreq" Text="陪伴与识别模式" Style="{StaticResource CardTitle}"/>
                  <TextBlock x:Name="HintFreq" Text="自动识别游戏(10-20s)/追剧/工作学习，画面不变本地跳过，拒绝废话" Style="{StaticResource CardSub}" Margin="0,3,0,10"/>
                  <UniformGrid Columns="4">
                    <Button x:Name="BtnModeSmart"    Tag="smart"    Content="✦ 智能陪伴" Style="{StaticResource Win11Pill}" Margin="0,0,5,0" Padding="6,6"/>
                    <Button x:Name="BtnModeReactive" Tag="reactive" Content="💬 响应回复" Style="{StaticResource Win11Pill}" Margin="0,0,5,0" Padding="6,6"/>
                    <Button x:Name="BtnModeGame"     Tag="game"     Content="🎮 游戏陪伴" Style="{StaticResource Win11Pill}" Margin="0,0,5,0" Padding="6,6"/>
                    <Button x:Name="BtnModeInterval" Tag="interval" Content="⏱ 定时观察" Style="{StaticResource Win11Pill}" Margin="0"       Padding="6,6"/>
                  </UniformGrid>
                  <UniformGrid x:Name="IntervalSubRow" Columns="4" Margin="0,8,0,0" Visibility="Collapsed">
                    <Button x:Name="BtnIv30"  Tag="30"  Content="30 秒"  Style="{StaticResource Win11Pill}" Margin="0,0,5,0" Padding="6,5"/>
                    <Button x:Name="BtnIv60"  Tag="60"  Content="1 分钟" Style="{StaticResource Win11Pill}" Margin="0,0,5,0" Padding="6,5"/>
                    <Button x:Name="BtnIv120" Tag="120" Content="2 分钟" Style="{StaticResource Win11Pill}" Margin="0,0,5,0" Padding="6,5"/>
                    <Button x:Name="BtnIv300" Tag="300" Content="5 分钟" Style="{StaticResource Win11Pill}" Margin="0"       Padding="6,5"/>
                  </UniformGrid>
                </StackPanel>
              </Border>

              <Border x:Name="CardReason" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblReason" Text="实时推理与工具反馈" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="HintReason" Text="思考与调用工具时在聊天末尾单行展示，完成后平滑替换为正文" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglReason" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardTelemetry" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblTelemetry" Text="上下文与余额 / 额度状态条" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubTelemetry" Text="实时显示上下文占比；中转/API显示余额，Claude 官方会员显示 5h 与周额度" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglTelemetry" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardMeetingDnd" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblMeetingDnd" Text="会议与全屏演示自动勿扰" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubMeetingDnd" Text="检测到腾讯会议、Zoom、Teams 或 PPT 放映时自动静默闭麦" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglMeetingDnd" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardHold" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,2">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblHold" Text="气泡停留时长" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubHold" Text="漫画气泡自动淡出前的展示秒数（鼠标悬停不消失）" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnHoldMinus" Content="−" Style="{StaticResource Win11StepBtn}"/>
                    <TextBlock x:Name="HoldVal" Text="10s" Width="42" TextAlignment="Center" Foreground="#1E1A17" FontSize="13.5" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" VerticalAlignment="Center"/>
                    <Button x:Name="BtnHoldPlus" Content="+" Style="{StaticResource Win11StepBtn}"/>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>

            <!-- PAGE 3: 语音与听音 -->
            <StackPanel x:Name="PageVoice" Visibility="Collapsed">
              <StackPanel.RenderTransform><TranslateTransform x:Name="PageVoiceMove" X="0" Y="0"/></StackPanel.RenderTransform>

              <Border x:Name="CardTts" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblTts" Text="语音播报 (Windows TTS)" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="HintTts" Text="使用系统内置 OneCore 中文人声自动朗读桌宠回复" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnTtsTest" Content="🔊 试听" Style="{StaticResource Win11Pill}" Margin="0,0,12,0" Padding="9,5" ToolTip="试听语音播报"/>
                    <CheckBox x:Name="TglTts" Style="{StaticResource Win11Toggle}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardVoicePick" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblVoicePick" Text="播报音色" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubVoicePick" Text="选择 Windows 原生中文语音包人声" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnVoiceYao"  Tag="yaoyao"   Content="瑶瑶" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnVoiceHui"  Tag="huihui"   Content="慧慧" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnVoiceKang" Tag="kangkang" Content="康康" Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardMic" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblMic" Text="用户麦克风输入" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="HintMic" Text="按住快捷键说话松开即发，或点击输入框右侧麦克风按钮" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglMic" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardMicHk" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblMicHk" Text="按住说话热键" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubMicHk" Text="全局任意窗口下按住说话，松开自动识别发送" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnHkRCtrl" Tag="rctrl" Content="右 Ctrl" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnHkF4"    Tag="f4"    Content="F4"      Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnHkAltV"  Tag="altv"  Content="Alt+V"   Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardSysAudio" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,2">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblSysAudio" Text="系统声音识别 (WASAPI 内录)" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="HintSysAudio" Text="识别视频、游戏与语音中的系统音频辅助理解，播报时自动防回声" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglSysAudio" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>
            </StackPanel>

            <!-- PAGE 4: 多 Agent 管家 -->
            <StackPanel x:Name="PageAgent" Visibility="Collapsed">
              <StackPanel.RenderTransform><TranslateTransform x:Name="PageAgentMove" X="0" Y="0"/></StackPanel.RenderTransform>

              <Border x:Name="CardMultiAgent" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblMultiAgent" Text="多 Agent 自动调度" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubMultiAgent" Text="复杂编码与长任务自动派发独立 Claude Agent 后台并行，主聊天秒回不阻塞" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglMultiAgent" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardMaxAgents" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblMaxAgents" Text="最大并行任务数" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubMaxAgents" Text="同时允许后台并发运行的独立 Agent 上限" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnMaxAg2" Tag="2" Content="2 个" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnMaxAg3" Tag="3" Content="3 个" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnMaxAg4" Tag="4" Content="4 个" Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardAgentWinPolicy" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblAgentPolicy" Text="子 Agent 窗口运行策略" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubAgentPolicy" Text="自动跟随「桌宠与系统 → Claude 后台方式」：托盘留存=后台静默不弹窗；保留窗口=弹出独立终端" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <Border x:Name="AgentPolicyBadge" Grid.Column="1" CornerRadius="6" Background="#16D77757" Padding="10,5" VerticalAlignment="Center">
                    <TextBlock x:Name="AgentPolicyTxt" Text="静默后台不弹窗" FontSize="11.5" FontWeight="SemiBold" FontFamily="Microsoft YaHei UI" Foreground="#9B3C1D"/>
                  </Border>
                </Grid>
              </Border>

              <Border x:Name="CardAgentPanel" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,2">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblAgentPanel" Text="后台任务看板与接管" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubAgentPanel" Text="查看实时进度、随时通过桌宠传达修改意见，或点击 >_ 跳入终端接管" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <Button x:Name="BtnOpenAgentsFromSet" Grid.Column="1" Content="⚡ 打开任务看板" Style="{StaticResource Win11Pill}" Padding="12,5.5" VerticalAlignment="Center"/>
                </Grid>
              </Border>
            </StackPanel>

            <!-- PAGE 5: 桌宠与系统 -->
            <StackPanel x:Name="PagePet" Visibility="Collapsed">
              <StackPanel.RenderTransform><TranslateTransform x:Name="PagePetMove" X="0" Y="0"/></StackPanel.RenderTransform>

              <Border x:Name="CardPetScale" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblPetScale" Text="桌宠显示尺寸" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubPetScale" Text="自由调节桌面小人缩放比例，适配不同屏幕分辨率" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnScaleSm" Tag="0.8"  Content="小"   Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnScaleMd" Tag="1.0"  Content="标准" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnScaleLg" Tag="1.25" Content="大"   Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardPetActivity" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblPetActivity" Text="自主动作频率" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubPetActivity" Text="控制四向散步、吹泡泡、拍球与跳跃的活跃程度（安静仅保留呼吸与跟随鼠标）" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnActQuiet"  Tag="quiet"  Content="安静" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnActNormal" Tag="normal" Content="适中" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnActLively" Tag="lively" Content="活泼" Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardStats" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblStats" Text="心情与饱食养成" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubStats" Text="互动、聊天与投喂可提升状态，数值偏低时主动撒娇提醒" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglStats" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardBackend" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblBackend" Text="Claude 后台方式" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="HintBackend" Text="同时控制主会话与多 Agent 后台运行形态（托盘留存默认不弹窗）" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnBackTray"   Content="托盘留存" Style="{StaticResource Win11Pill}" Margin="0,0,4,0"/>
                    <Button x:Name="BtnBackWindow" Content="保留窗口" Style="{StaticResource Win11Pill}"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardAutostart" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,7">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblAutostart" Text="开机自动启动" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubAutostart" Text="登录 Windows 后静默自启，源码常驻 %LOCALAPPDATA%\ClaudePet" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <CheckBox x:Name="TglAutostart" Grid.Column="1" Style="{StaticResource Win11Toggle}"/>
                </Grid>
              </Border>

              <Border x:Name="CardQuick" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="15,11" Margin="0,0,0,2">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0">
                    <TextBlock x:Name="LblQuick" Text="桌面快捷操作" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubQuick" Text="重置桌宠坐标、发送气泡预览或锁定鼠标穿透" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnResetPos"    Content="复位" Style="{StaticResource Win11Pill}" Margin="0,0,4,0" Padding="9,5.5"/>
                    <Button x:Name="BtnTestBubble"  Content="预览" Style="{StaticResource Win11Pill}" Margin="0,0,4,0" Padding="9,5.5"/>
                    <Button x:Name="BtnPassthrough" Content="穿透锁定" Style="{StaticResource Win11Pill}" Padding="9,5.5"/>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>

            <!-- PAGE 6: 关于与更新 -->
            <StackPanel x:Name="PageAbout" Visibility="Collapsed">
              <StackPanel.RenderTransform><TranslateTransform x:Name="PageAboutMove" X="0" Y="0"/></StackPanel.RenderTransform>

              <Border x:Name="CardAboutHero" CornerRadius="8" Background="#FFFFFFFF" BorderThickness="1" Padding="18,16" Margin="0,0,0,8">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <Viewbox Grid.Column="0" Width="46" Height="38" Margin="0,0,15,0" VerticalAlignment="Center" Stretch="Uniform">
                    <Canvas Width="32" Height="26" SnapsToDevicePixels="True">
                      <Rectangle Canvas.Left="4" Canvas.Top="2" Width="24" Height="16" RadiusX="3" RadiusY="3" Fill="#D77757"/>
                      <Rectangle Canvas.Left="1" Canvas.Top="8.5" Width="30" Height="5.5" RadiusX="2" RadiusY="2" Fill="#D77757"/>
                      <Rectangle Canvas.Left="5.5" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                      <Rectangle Canvas.Left="10.8" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                      <Rectangle Canvas.Left="17.7" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                      <Rectangle Canvas.Left="23" Canvas.Top="18" Width="3.5" Height="5.5" RadiusX="1.2" RadiusY="1.2" Fill="#D77757"/>
                      <Rectangle Canvas.Left="9.2" Canvas.Top="7" Width="3.4" Height="5.2" RadiusX="1.4" RadiusY="1.4" Fill="#1E1816"/>
                      <Rectangle Canvas.Left="19.4" Canvas.Top="7" Width="3.4" Height="5.2" RadiusX="1.4" RadiusY="1.4" Fill="#1E1816"/>
                    </Canvas>
                  </Viewbox>
                  <StackPanel Grid.Column="1" VerticalAlignment="Center">
                    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                      <TextBlock x:Name="LblAboutName" Text="ClaudePet" FontSize="17" FontWeight="Bold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#1E1A17" VerticalAlignment="Center"/>
                      <Border x:Name="AboutVerBadge" CornerRadius="5" Background="#24D77757" Padding="7,2" Margin="9,0,0,0" VerticalAlignment="Center">
                        <TextBlock x:Name="AboutVerTxt" Text="v0.23.2" FontSize="11" FontWeight="SemiBold" FontFamily="Segoe UI Variable Text, Consolas" Foreground="#9B3C1D"/>
                      </Border>
                    </StackPanel>
                    <TextBlock x:Name="SubAboutHero" Text="Claude Code 桌面宠物 · 多 Agent 管家 · 原生 Windows 11 桌面陪伴" Style="{StaticResource CardSub}" Margin="0,4,0,0"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardAboutUpdate" CornerRadius="8" Background="#FFFFFFFF" BorderThickness="1" Padding="16,12" Margin="0,0,0,8">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,14,0">
                    <TextBlock x:Name="LblAboutUpdate" Text="检查更新 (GitHub Releases)" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="AboutUpdateStatus" Text="当前版本 v0.23.2 · 点击检测 GitHub 最新发布包" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="BtnDownloadUpdate" Content="↓ 前往下载" Style="{StaticResource Win11Pill}" Margin="0,0,6,0" Visibility="Collapsed"/>
                    <Button x:Name="BtnCheckUpdate"    Content="↻ 检查更新" Style="{StaticResource Win11Pill}" Padding="12,6"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="CardAboutTime" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="16,12" Margin="0,0,0,8">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,14,0">
                    <TextBlock x:Name="LblAboutTime" Text="陪伴时长与兑换资产" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="AboutTimeTxt" Text="累计陪伴 0分钟 · 可用时长 15 分 · 已解锁服装 2 / 12 套" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <Border x:Name="AboutCoinBadge" Grid.Column="1" CornerRadius="6" Background="#16D77757" Padding="10,5" VerticalAlignment="Center">
                    <TextBlock x:Name="AboutCoinTxt" Text="⏱ 15 分" FontSize="12" FontWeight="SemiBold" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" Foreground="#9B3C1D"/>
                  </Border>
                </Grid>
              </Border>

              <Border x:Name="CardAboutRepo" CornerRadius="8" Background="#FFFFFF" BorderThickness="1" Padding="16,12" Margin="0,0,0,2">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,14,0">
                    <TextBlock x:Name="LblAboutRepo" Text="开源仓库与致谢" Style="{StaticResource CardTitle}"/>
                    <TextBlock x:Name="SubAboutRepo" Text="Belate-stay/ClaudePet · MIT 协议开源 · 内置字体：霞鹜文楷 (SIL OFL 1.1)" Style="{StaticResource CardSub}"/>
                  </StackPanel>
                  <Button x:Name="BtnAboutGitHub" Grid.Column="1" Content="打开 GitHub ↗" Style="{StaticResource Win11Pill}" Padding="12,6" VerticalAlignment="Center"/>
                </Grid>
              </Border>
            </StackPanel>

          </Grid>
        </ScrollViewer>
      </Grid>
    </Grid>
    </Border>
  </Grid>
</Window>
"@

try {
  $script:winPet      = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $petXaml))
  $script:winBubble   = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $bubXaml))
  $script:winMenu     = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $menuXaml))
  $script:winSettings = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $settingsXaml))

  $script:petCanvas     = $script:winPet.FindName('PetCanvas')

  $script:menuCard      = $script:winMenu.FindName('MenuCard')
  $script:menuShadowBg  = $script:winMenu.FindName('MenuShadowBg')
  $script:menuSurface   = $script:winMenu.FindName('MenuSurface')
  $script:menuShadow    = $script:winMenu.FindName('MenuShadow')
  $script:menuScale     = $script:winMenu.FindName('MenuScale')
  $script:menuMove      = $script:winMenu.FindName('MenuMove')
  $script:mnuStatsWrap  = $script:winMenu.FindName('MnuStatsWrap')
  $script:mnuMoodTxt    = $script:winMenu.FindName('MnuMoodTxt')
  $script:mnuHungerTxt  = $script:winMenu.FindName('MnuHungerTxt')
  $script:mnuTelWrap    = $script:winMenu.FindName('MnuTelWrap')
  $script:mnuCtxTxt     = $script:winMenu.FindName('MnuCtxTxt')
  $script:mnuBalTxt     = $script:winMenu.FindName('MnuBalTxt')
  $script:mnuReply      = $script:winMenu.FindName('MnuReply')
  $script:mnuSessions   = $script:winMenu.FindName('MnuSessions')
  $script:mnuAgents     = $script:winMenu.FindName('MnuAgents')
  $script:mnuTools      = $script:winMenu.FindName('MnuTools')
  $script:mnuFeed       = $script:winMenu.FindName('MnuFeed')
  $script:mnuModeBar      = $script:winMenu.FindName('MnuModeBar')
  $script:mnuModeBtns     = @(
    $script:winMenu.FindName('MnuModeSmart'),
    $script:winMenu.FindName('MnuModeReactive'),
    $script:winMenu.FindName('MnuModeGame')
  )
  $script:mnuSnip         = $script:winMenu.FindName('MnuSnip')
  $script:mnuWardrobe     = $script:winMenu.FindName('MnuWardrobe')
  $script:mnuSettings     = $script:winMenu.FindName('MnuSettings')
  $script:mnuDiv          = $script:winMenu.FindName('MnuDiv')
  $script:mnuMuteTts      = $script:winMenu.FindName('MnuMuteTts')
  $script:mnuHide         = $script:winMenu.FindName('MnuHide')
  $script:mnuQuit         = $script:winMenu.FindName('MnuQuit')

  $script:liveStatusCard     = $script:winBubble.FindName('LiveStatusCard')
  $script:liveStatusShadowBg = $script:winBubble.FindName('LiveStatusShadowBg')
  $script:liveStatusSurface  = $script:winBubble.FindName('LiveStatusSurface')
  $script:liveStatusShadow   = $script:winBubble.FindName('LiveStatusShadow')
  $script:liveStatusDot      = $script:winBubble.FindName('LiveStatusDot')
  $script:liveStatusTxt      = $script:winBubble.FindName('LiveStatusTxt')

  $script:liveHost       = $script:winBubble.FindName('LiveBubbleHost')
  $script:cardOutgoing   = $script:winBubble.FindName('CardOutgoing')
  $script:pathOutgoing   = $script:winBubble.FindName('PathOutgoing')
  $script:padOutgoing    = $script:winBubble.FindName('PadOutgoing')
  $script:txtOutgoing    = $script:winBubble.FindName('TxtOutgoing')
  $script:outShadow      = $script:winBubble.FindName('OutShadow')
  $script:outTextShadow  = New-Object System.Windows.Media.Effects.DropShadowEffect
  $script:outScale       = $script:winBubble.FindName('OutScale')
  $script:outMove        = $script:winBubble.FindName('OutMove')

  $script:cardCurrent    = $script:winBubble.FindName('CardCurrent')
  $script:pathCurrent    = $script:winBubble.FindName('PathCurrent')
  $script:padCurrent     = $script:winBubble.FindName('PadCurrent')
  $script:txtCurrent     = $script:winBubble.FindName('TxtCurrent')
  $script:curShadow      = $script:winBubble.FindName('CurShadow')
  $script:curTextShadow  = New-Object System.Windows.Media.Effects.DropShadowEffect
  $script:curScale       = $script:winBubble.FindName('CurScale')
  $script:curMove        = $script:winBubble.FindName('CurMove')
  $script:bubbleTopBtns  = $script:winBubble.FindName('BubbleTopBtns')
  $script:btnBubbleCopy  = $script:winBubble.FindName('BtnBubbleCopy')
  $script:bubCopyPath    = $script:winBubble.FindName('BubCopyPath')
  $script:btnBubbleClose = $script:winBubble.FindName('BtnBubbleClose')
  $script:closeXPath     = $script:winBubble.FindName('CloseXPath')

  $script:chatDrawer        = $script:winBubble.FindName('ChatDrawer')
  $script:drawerScale       = $script:winBubble.FindName('DrawerScale')
  $script:drawerMove        = $script:winBubble.FindName('DrawerMove')
  $script:logCard           = $script:winBubble.FindName('LogCard')
  $script:logShadowBg       = $script:winBubble.FindName('LogShadowBg')
  $script:logSurface        = $script:winBubble.FindName('LogSurface')
  $script:logShadow         = $script:winBubble.FindName('LogShadow')
  $script:logTelBar         = $script:winBubble.FindName('LogTelBar')
  $script:ctxBarTrack       = $script:winBubble.FindName('CtxBarTrack')
  $script:ctxBarFill        = $script:winBubble.FindName('CtxBarFill')
  $script:ctxTxt            = $script:winBubble.FindName('CtxTxt')
  $script:telSep            = $script:winBubble.FindName('TelSep')
  $script:btnBalRefresh     = $script:winBubble.FindName('BtnBalRefresh')
  $script:balTxt            = $script:winBubble.FindName('BalTxt')
  $script:logScroll         = $script:winBubble.FindName('LogScroll')
  $script:logPanel          = $script:winBubble.FindName('LogPanel')
  $script:inputCard         = $script:winBubble.FindName('InputCard')
  $script:inputShadowBg     = $script:winBubble.FindName('InputShadowBg')
  $script:inputSurface      = $script:winBubble.FindName('InputSurface')
  $script:inputShadow       = $script:winBubble.FindName('InputShadow')
  $script:inputTelBar       = $script:winBubble.FindName('InputTelBar')
  $script:inCtxBarTrack     = $script:winBubble.FindName('InCtxBarTrack')
  $script:inCtxBarFill      = $script:winBubble.FindName('InCtxBarFill')
  $script:inCtxTxt          = $script:winBubble.FindName('InCtxTxt')
  $script:inTelSep          = $script:winBubble.FindName('InTelSep')
  $script:btnInBalRefresh   = $script:winBubble.FindName('BtnInBalRefresh')
  $script:inBalTxt          = $script:winBubble.FindName('InBalTxt')
  $script:attachBar         = $script:winBubble.FindName('AttachBar')
  $script:attachTxt         = $script:winBubble.FindName('AttachTxt')
  $script:btnAttachClear    = $script:winBubble.FindName('BtnAttachClear')
  $script:attachClearPath   = $script:winBubble.FindName('AttachClearPath')
  $script:slashPopup        = $script:winBubble.FindName('SlashPopup')
  $script:slashShadowBg     = $script:winBubble.FindName('SlashShadowBg')
  $script:slashSurface      = $script:winBubble.FindName('SlashSurface')
  $script:slashMove         = $script:winBubble.FindName('SlashMove')
  $script:slashShadow       = $script:winBubble.FindName('SlashShadow')
  $script:slashList         = $script:winBubble.FindName('SlashList')
  $script:inputBox          = $script:winBubble.FindName('InputBox')
  $script:inputPlaceholder  = $script:winBubble.FindName('InputPlaceholder')
  $script:btnSend           = $script:winBubble.FindName('BtnSend')
  $script:chatTopBtns       = $script:winBubble.FindName('ChatTopBtns')
  $script:btnTermTop        = $script:winBubble.FindName('BtnTermTop')
  $script:termTopPath       = $script:winBubble.FindName('TermTopPath')
  $script:btnCollapseTop    = $script:winBubble.FindName('BtnCollapseTop')
  $script:chevTopPath       = $script:winBubble.FindName('ChevTopPath')
  $script:btnTermInline     = $script:winBubble.FindName('BtnTermInline')
  $script:termInlinePath    = $script:winBubble.FindName('TermInlinePath')
  $script:btnCollapseInline = $script:winBubble.FindName('BtnCollapseInline')
  $script:chevInlinePath    = $script:winBubble.FindName('ChevInlinePath')
  $script:btnMic            = $script:winBubble.FindName('BtnMic')
  $script:micPath           = $script:winBubble.FindName('MicPath')

  # Multi-Agent Task Manager Panel (in winBubble)
  $script:agentsPanel        = $script:winBubble.FindName('AgentsPanel')
  $script:agentsShadowBg     = $script:winBubble.FindName('AgentsShadowBg')
  $script:agentsSurface      = $script:winBubble.FindName('AgentsSurface')
  $script:agentsShadow       = $script:winBubble.FindName('AgentsShadow')
  $script:agentsScale        = $script:winBubble.FindName('AgentsScale')
  $script:agentsMove         = $script:winBubble.FindName('AgentsMove')
  $script:agentsTitle        = $script:winBubble.FindName('AgentsTitle')
  $script:agentsSub          = $script:winBubble.FindName('AgentsSub')
  $script:agentsScroll       = $script:winBubble.FindName('AgentsScroll')
  $script:agentsList         = $script:winBubble.FindName('AgentsList')
  $script:btnAgentsClearDone = $script:winBubble.FindName('BtnAgentsClearDone')
  $script:btnAgentsOpenSet   = $script:winBubble.FindName('BtnAgentsOpenSet')
  $script:btnAgentsClose     = $script:winBubble.FindName('BtnAgentsClose')

  # Standalone Native Windows 11 Settings Window (in winSettings)
  $script:settingsWinCard   = $script:winSettings.FindName('SettingsWinCard')
  $script:setWinShadowBg    = $script:winSettings.FindName('SetWinShadowBg')
  $script:setWinSurface     = $script:winSettings.FindName('SetWinSurface')
  $script:setWinShadow      = $script:winSettings.FindName('SetWinShadow')
  $script:setWinScale       = $script:winSettings.FindName('SetWinScale')
  $script:setWinMove        = $script:winSettings.FindName('SetWinMove')
  $script:setSidebar        = $script:winSettings.FindName('SetSidebar')
  $script:setDragLeft       = $script:winSettings.FindName('SetDragLeft')
  $script:setDragTop        = $script:winSettings.FindName('SetDragTop')
  $script:setBrandTitle     = $script:winSettings.FindName('SetBrandTitle')
  $script:setBrandSub       = $script:winSettings.FindName('SetBrandSub')
  $script:setPageHeading    = $script:winSettings.FindName('SetPageHeading')
  $script:setClosePath      = $script:winSettings.FindName('SetClosePath')
  $script:setScroll         = $script:winSettings.FindName('SetScroll')
  $script:tabLook           = $script:winSettings.FindName('TabLook')
  $script:tabChat           = $script:winSettings.FindName('TabChat')
  $script:tabVoice          = $script:winSettings.FindName('TabVoice')
  $script:tabAgent          = $script:winSettings.FindName('TabAgent')
  $script:tabPet            = $script:winSettings.FindName('TabPet')
  $script:tabAbout          = $script:winSettings.FindName('TabAbout')
  $script:navIndLook        = $script:winSettings.FindName('NavIndLook')
  $script:navIndChat        = $script:winSettings.FindName('NavIndChat')
  $script:navIndVoice       = $script:winSettings.FindName('NavIndVoice')
  $script:navIndAgent       = $script:winSettings.FindName('NavIndAgent')
  $script:navIndPet         = $script:winSettings.FindName('NavIndPet')
  $script:navIndAbout       = $script:winSettings.FindName('NavIndAbout')
  $script:navIndLookSc      = $script:winSettings.FindName('NavIndLookSc')
  $script:navIndChatSc      = $script:winSettings.FindName('NavIndChatSc')
  $script:navIndVoiceSc     = $script:winSettings.FindName('NavIndVoiceSc')
  $script:navIndAgentSc     = $script:winSettings.FindName('NavIndAgentSc')
  $script:navIndPetSc       = $script:winSettings.FindName('NavIndPetSc')
  $script:navIndAboutSc     = $script:winSettings.FindName('NavIndAboutSc')
  $script:pageLook          = $script:winSettings.FindName('PageLook')
  $script:pageChat          = $script:winSettings.FindName('PageChat')
  $script:pageVoice         = $script:winSettings.FindName('PageVoice')
  $script:pageAgent         = $script:winSettings.FindName('PageAgent')
  $script:pagePet           = $script:winSettings.FindName('PagePet')
  $script:pageAbout         = $script:winSettings.FindName('PageAbout')
  $script:pageLookMove      = $script:winSettings.FindName('PageLookMove')
  $script:pageChatMove      = $script:winSettings.FindName('PageChatMove')
  $script:pageVoiceMove     = $script:winSettings.FindName('PageVoiceMove')
  $script:pageAgentMove     = $script:winSettings.FindName('PageAgentMove')
  $script:pagePetMove       = $script:winSettings.FindName('PagePetMove')
  $script:pageAboutMove     = $script:winSettings.FindName('PageAboutMove')
  $script:ghLogoPath        = $script:winSettings.FindName('GhLogoPath')
  $script:lblAboutName      = $script:winSettings.FindName('LblAboutName')
  $script:aboutVerBadge     = $script:winSettings.FindName('AboutVerBadge')
  $script:aboutVerTxt       = $script:winSettings.FindName('AboutVerTxt')
  $script:aboutUpdateStatus = $script:winSettings.FindName('AboutUpdateStatus')
  $script:btnCheckUpdate    = $script:winSettings.FindName('BtnCheckUpdate')
  $script:btnDownloadUpdate = $script:winSettings.FindName('BtnDownloadUpdate')
  $script:aboutTimeTxt      = $script:winSettings.FindName('AboutTimeTxt')
  $script:aboutCoinBadge    = $script:winSettings.FindName('AboutCoinBadge')
  $script:aboutCoinTxt      = $script:winSettings.FindName('AboutCoinTxt')
  $script:btnAboutGitHub    = $script:winSettings.FindName('BtnAboutGitHub')
  $script:setPreviewBox     = $script:winSettings.FindName('SetPreviewBox')
  $script:setPreviewTxt     = $script:winSettings.FindName('SetPreviewTxt')
  $script:setPreviewShadow  = New-Object System.Windows.Media.Effects.DropShadowEffect
  $script:setTelReadout     = $script:winSettings.FindName('SetTelReadout')
  $script:setTelTxt         = $script:winSettings.FindName('SetTelTxt')
  $script:setStatsReadout   = $script:winSettings.FindName('SetStatsReadout')
  $script:setStatsTxt       = $script:winSettings.FindName('SetStatsTxt')
  $script:btnSetToChat      = $script:winSettings.FindName('BtnSetToChat')
  $script:btnSetClose       = $script:winSettings.FindName('BtnSetClose')
  $script:btnPassthrough    = $script:winSettings.FindName('BtnPassthrough')

  $script:setCards = @(
    $script:winSettings.FindName('CardTheme'),     $script:winSettings.FindName('CardAcrylic'),
    $script:winSettings.FindName('CardStyle'),     $script:winSettings.FindName('CardFont'),
    $script:winSettings.FindName('CardFs'),        $script:winSettings.FindName('CardColor'),
    $script:winSettings.FindName('CardFreq'),      $script:winSettings.FindName('CardReason'),
    $script:winSettings.FindName('CardTelemetry'), $script:winSettings.FindName('CardMeetingDnd'),
    $script:winSettings.FindName('CardHold'),      $script:winSettings.FindName('CardTts'),
    $script:winSettings.FindName('CardVoicePick'), $script:winSettings.FindName('CardMic'),
    $script:winSettings.FindName('CardMicHk'),     $script:winSettings.FindName('CardSysAudio'),
    $script:winSettings.FindName('CardMultiAgent'),$script:winSettings.FindName('CardMaxAgents'),
    $script:winSettings.FindName('CardAgentWinPolicy'), $script:winSettings.FindName('CardAgentPanel'),
    $script:winSettings.FindName('CardPetScale'),  $script:winSettings.FindName('CardPetActivity'),
    $script:winSettings.FindName('CardStats'),     $script:winSettings.FindName('CardBackend'),
    $script:winSettings.FindName('CardAutostart'), $script:winSettings.FindName('CardQuick'),
    $script:winSettings.FindName('CardAboutHero'), $script:winSettings.FindName('CardAboutUpdate'),
    $script:winSettings.FindName('CardAboutTime'), $script:winSettings.FindName('CardAboutRepo')
  )
  $script:secLabels = @(
    $script:winSettings.FindName('LblTheme'),      $script:winSettings.FindName('LblAcrylic'),
    $script:winSettings.FindName('LblStyle'),      $script:winSettings.FindName('LblFont'),
    $script:winSettings.FindName('LblFs'),         $script:winSettings.FindName('LblColor'),
    $script:winSettings.FindName('LblFreq'),       $script:winSettings.FindName('LblReason'),
    $script:winSettings.FindName('LblTelemetry'),  $script:winSettings.FindName('LblMeetingDnd'),
    $script:winSettings.FindName('LblHold'),       $script:winSettings.FindName('LblTts'),
    $script:winSettings.FindName('LblVoicePick'),  $script:winSettings.FindName('LblMic'),
    $script:winSettings.FindName('LblMicHk'),      $script:winSettings.FindName('LblSysAudio'),
    $script:winSettings.FindName('LblMultiAgent'), $script:winSettings.FindName('LblMaxAgents'),
    $script:winSettings.FindName('LblAgentPolicy'),$script:winSettings.FindName('LblAgentPanel'),
    $script:winSettings.FindName('LblPetScale'),   $script:winSettings.FindName('LblPetActivity'),
    $script:winSettings.FindName('LblStats'),      $script:winSettings.FindName('LblBackend'),
    $script:winSettings.FindName('LblAutostart'),  $script:winSettings.FindName('LblQuick'),
    $script:winSettings.FindName('LblAboutUpdate'),$script:winSettings.FindName('LblAboutTime'),
    $script:winSettings.FindName('LblAboutRepo')
  )
  $script:hintLabels = @(
    $script:winSettings.FindName('SubTheme'),      $script:winSettings.FindName('SubAcrylic'),
    $script:winSettings.FindName('SubStyle'),      $script:winSettings.FindName('SubFont'),
    $script:winSettings.FindName('SubFs'),         $script:winSettings.FindName('SubColor'),
    $script:winSettings.FindName('HintFreq'),      $script:winSettings.FindName('HintReason'),
    $script:winSettings.FindName('SubTelemetry'),  $script:winSettings.FindName('SubMeetingDnd'),
    $script:winSettings.FindName('SubHold'),       $script:winSettings.FindName('HintTts'),
    $script:winSettings.FindName('SubVoicePick'),  $script:winSettings.FindName('HintMic'),
    $script:winSettings.FindName('SubMicHk'),      $script:winSettings.FindName('HintSysAudio'),
    $script:winSettings.FindName('SubMultiAgent'), $script:winSettings.FindName('SubMaxAgents'),
    $script:winSettings.FindName('SubAgentPolicy'),$script:winSettings.FindName('SubAgentPanel'),
    $script:winSettings.FindName('SubPetScale'),   $script:winSettings.FindName('SubPetActivity'),
    $script:winSettings.FindName('SubStats'),      $script:winSettings.FindName('HintBackend'),
    $script:winSettings.FindName('SubAutostart'),  $script:winSettings.FindName('SubQuick'),
    $script:winSettings.FindName('SubAboutHero'),  $script:winSettings.FindName('AboutUpdateStatus'),
    $script:winSettings.FindName('AboutTimeTxt'),  $script:winSettings.FindName('SubAboutRepo')
  )
  # Native Win11 ToggleSwitches
  $script:tglAcrylic    = $script:winSettings.FindName('TglAcrylic')
  $script:tglReason     = $script:winSettings.FindName('TglReason')
  $script:tglTelemetry  = $script:winSettings.FindName('TglTelemetry')
  $script:tglMeetingDnd = $script:winSettings.FindName('TglMeetingDnd')
  $script:tglTts        = $script:winSettings.FindName('TglTts')
  $script:tglMic        = $script:winSettings.FindName('TglMic')
  $script:tglSysAudio   = $script:winSettings.FindName('TglSysAudio')
  $script:tglMultiAgent = $script:winSettings.FindName('TglMultiAgent')
  $script:tglStats      = $script:winSettings.FindName('TglStats')
  $script:tglAutostart  = $script:winSettings.FindName('TglAutostart')
  $script:allToggles    = @(
    $script:tglAcrylic, $script:tglReason, $script:tglTelemetry, $script:tglMeetingDnd,
    $script:tglTts, $script:tglMic, $script:tglSysAudio, $script:tglMultiAgent,
    $script:tglStats, $script:tglAutostart
  )
  $script:scaleBtns = @(
    $script:winSettings.FindName('BtnScaleSm'),
    $script:winSettings.FindName('BtnScaleMd'),
    $script:winSettings.FindName('BtnScaleLg')
  )
  $script:activityBtns = @(
    $script:winSettings.FindName('BtnActQuiet'),
    $script:winSettings.FindName('BtnActNormal'),
    $script:winSettings.FindName('BtnActLively')
  )
  $script:maxAgentBtns = @(
    $script:winSettings.FindName('BtnMaxAg2'),
    $script:winSettings.FindName('BtnMaxAg3'),
    $script:winSettings.FindName('BtnMaxAg4')
  )
  $script:agentPolicyBadge     = $script:winSettings.FindName('AgentPolicyBadge')
  $script:agentPolicyTxt       = $script:winSettings.FindName('AgentPolicyTxt')
  $script:btnOpenAgentsFromSet = $script:winSettings.FindName('BtnOpenAgentsFromSet')
  $script:btnTtsTest     = $script:winSettings.FindName('BtnTtsTest')
  $script:voiceBtns = @(
    $script:winSettings.FindName('BtnVoiceYao'),
    $script:winSettings.FindName('BtnVoiceHui'),
    $script:winSettings.FindName('BtnVoiceKang')
  )
  $script:hkBtns = @(
    $script:winSettings.FindName('BtnHkRCtrl'),
    $script:winSettings.FindName('BtnHkF4'),
    $script:winSettings.FindName('BtnHkAltV')
  )
  $script:btnThemeAuto   = $script:winSettings.FindName('BtnThemeAuto')
  $script:btnThemeLight  = $script:winSettings.FindName('BtnThemeLight')
  $script:btnThemeDark   = $script:winSettings.FindName('BtnThemeDark')
  $script:btnFsMinus     = $script:winSettings.FindName('BtnFsMinus')
  $script:fsVal          = $script:winSettings.FindName('FsVal')
  $script:btnFsPlus      = $script:winSettings.FindName('BtnFsPlus')
  $script:btnFont        = $script:winSettings.FindName('BtnFont')
  $script:btnStyleBubble = $script:winSettings.FindName('BtnStyleBubble')
  $script:btnStyleLyrics = $script:winSettings.FindName('BtnStyleLyrics')
  $script:btnHoldMinus   = $script:winSettings.FindName('BtnHoldMinus')
  $script:holdVal        = $script:winSettings.FindName('HoldVal')
  $script:btnHoldPlus    = $script:winSettings.FindName('BtnHoldPlus')
  $script:btnBackTray    = $script:winSettings.FindName('BtnBackTray')
  $script:btnBackWindow  = $script:winSettings.FindName('BtnBackWindow')
  $script:btnToolSnip     = $script:winBubble.FindName('BtnToolSnip')
  $script:btnToolPomodoro = $script:winBubble.FindName('BtnToolPomodoro')
  $script:btnResetPos    = $script:winSettings.FindName('BtnResetPos')
  $script:btnTestBubble  = $script:winSettings.FindName('BtnTestBubble')
  $script:swatches = @(
    $script:winSettings.FindName('CbAuto'), $script:winSettings.FindName('Cb1'),
    $script:winSettings.FindName('Cb2'),    $script:winSettings.FindName('Cb3'),
    $script:winSettings.FindName('Cb4'),    $script:winSettings.FindName('Cb5'),
    $script:winSettings.FindName('Cb6')
  )
  $script:hintFreq       = $script:winSettings.FindName('HintFreq')
  $script:intervalSubRow = $script:winSettings.FindName('IntervalSubRow')
  $script:modeBtns = @(
    $script:winSettings.FindName('BtnModeSmart'),
    $script:winSettings.FindName('BtnModeReactive'),
    $script:winSettings.FindName('BtnModeGame'),
    $script:winSettings.FindName('BtnModeInterval')
  )
  $script:intervalBtns = @(
    $script:winSettings.FindName('BtnIv30'),  $script:winSettings.FindName('BtnIv60'),
    $script:winSettings.FindName('BtnIv120'), $script:winSettings.FindName('BtnIv300')
  )

  # Tools Panel
  $script:toolsPanel    = $script:winBubble.FindName('ToolsPanel')
  $script:toolsShadowBg = $script:winBubble.FindName('ToolsShadowBg')
  $script:toolsSurface  = $script:winBubble.FindName('ToolsSurface')
  $script:toolsShadow   = $script:winBubble.FindName('ToolsShadow')
  $script:toolsScale    = $script:winBubble.FindName('ToolsScale')
  $script:toolsMove     = $script:winBubble.FindName('ToolsMove')
  $script:toolsTitle    = $script:winBubble.FindName('ToolsTitle')
  $script:btnSrcClip    = $script:winBubble.FindName('BtnSrcClip')
  $script:btnSrcScreen  = $script:winBubble.FindName('BtnSrcScreen')
  $script:toolSourceBox = $script:winBubble.FindName('ToolSourceBox')
  $script:toolSourceTxt = $script:winBubble.FindName('ToolSourceTxt')
  $script:btnToolsClose = $script:winBubble.FindName('BtnToolsClose')
  $script:toolBtns = @(
    $script:winBubble.FindName('ToolTranslate'), $script:winBubble.FindName('ToolSummarize'),
    $script:winBubble.FindName('ToolExplain'),   $script:winBubble.FindName('ToolPolish'),
    $script:winBubble.FindName('ToolFix'),       $script:winBubble.FindName('ToolExtract')
  )

  # Sessions (/resume) Panel
  $script:sessionsPanel = $script:winBubble.FindName('SessionsPanel')
  $script:sessShadowBg  = $script:winBubble.FindName('SessShadowBg')
  $script:sessSurface   = $script:winBubble.FindName('SessSurface')
  $script:sessShadow    = $script:winBubble.FindName('SessShadow')
  $script:sessScale     = $script:winBubble.FindName('SessScale')
  $script:sessMove      = $script:winBubble.FindName('SessMove')
  $script:sessTitle     = $script:winBubble.FindName('SessTitle')
  $script:btnNewSession = $script:winBubble.FindName('BtnNewSession')
  $script:sessScroll    = $script:winBubble.FindName('SessScroll')
  $script:sessList      = $script:winBubble.FindName('SessList')
  $script:btnSessClose  = $script:winBubble.FindName('BtnSessClose')

  # Paginated Wardrobe & Feed
  $script:wardrobePanel = $script:winBubble.FindName('WardrobePanel')
  $script:wardShadowBg  = $script:winBubble.FindName('WardShadowBg')
  $script:wardSurface   = $script:winBubble.FindName('WardSurface')
  $script:wardShadow    = $script:winBubble.FindName('WardShadow')
  $script:wardScale     = $script:winBubble.FindName('WardScale')
  $script:wardMove      = $script:winBubble.FindName('WardMove')
  $script:wardTitle     = $script:winBubble.FindName('WardTitle')
  $script:wardCoinBadge = $script:winBubble.FindName('WardCoinBadge')
  $script:wardCoinTxt   = $script:winBubble.FindName('WardCoinTxt')
  $script:wardSub       = $script:winBubble.FindName('WardSub')
  $script:wardGrid      = $script:winBubble.FindName('WardGrid')
  $script:wardPageMove  = $script:winBubble.FindName('WardPageMove')
  $script:btnWardPrev   = $script:winBubble.FindName('BtnWardPrev')
  $script:wardPageTxt   = $script:winBubble.FindName('WardPageTxt')
  $script:btnWardNext   = $script:winBubble.FindName('BtnWardNext')
  $script:btnWardUnlock = $script:winBubble.FindName('BtnWardUnlock')
  $script:btnWardClose  = $script:winBubble.FindName('BtnWardClose')
  $script:outfitBtns    = @()

  $script:feedPanel         = $script:winBubble.FindName('FeedPanel')
  $script:feedShadowBg      = $script:winBubble.FindName('FeedShadowBg')
  $script:feedSurface       = $script:winBubble.FindName('FeedSurface')
  $script:feedShadow        = $script:winBubble.FindName('FeedShadow')
  $script:feedScale         = $script:winBubble.FindName('FeedScale')
  $script:feedMove          = $script:winBubble.FindName('FeedMove')
  $script:feedTitle         = $script:winBubble.FindName('FeedTitle')
  $script:feedCoinBadge     = $script:winBubble.FindName('FeedCoinBadge')
  $script:feedCoinTxt       = $script:winBubble.FindName('FeedCoinTxt')
  $script:feedStatsBox      = $script:winBubble.FindName('FeedStatsBox')
  $script:feedMoodVal       = $script:winBubble.FindName('FeedMoodVal')
  $script:feedMoodBar       = $script:winBubble.FindName('FeedMoodBar')
  $script:feedMoodFillCol   = $script:winBubble.FindName('FeedMoodFillCol')
  $script:feedMoodRestCol   = $script:winBubble.FindName('FeedMoodRestCol')
  $script:feedHungerVal     = $script:winBubble.FindName('FeedHungerVal')
  $script:feedHungerBar     = $script:winBubble.FindName('FeedHungerBar')
  $script:feedHungerFillCol = $script:winBubble.FindName('FeedHungerFillCol')
  $script:feedHungerRestCol = $script:winBubble.FindName('FeedHungerRestCol')
  $script:feedHint      = $script:winBubble.FindName('FeedHint')
  $script:feedGrid      = $script:winBubble.FindName('FeedGrid')
  $script:feedPageMove  = $script:winBubble.FindName('FeedPageMove')
  $script:btnFeedPrev   = $script:winBubble.FindName('BtnFeedPrev')
  $script:feedPageTxt   = $script:winBubble.FindName('FeedPageTxt')
  $script:btnFeedNext   = $script:winBubble.FindName('BtnFeedNext')
  $script:btnFeedClose  = $script:winBubble.FindName('BtnFeedClose')
  $script:foodBtns      = @()
  Log 'loaded xaml'
} catch {
  Log "ERR startup xaml: $($_.Exception.Message)"
  throw
}

# ---- Apple / Fluent 2 Borderless Floating Glass Palettes (Specular Rim + Deep Ambient Shadow) ----
$script:bc = New-Object System.Windows.Media.BrushConverter
function Br([string]$hex) { return $script:bc.ConvertFromString($hex) }
function Col([string]$hex) { return [System.Windows.Media.ColorConverter]::ConvertFromString($hex) }
function New-SpecularRim([string]$topHex, [string]$midHex) {
  $lg = New-Object System.Windows.Media.LinearGradientBrush
  $lg.StartPoint = New-Object System.Windows.Point(0, 0)
  $lg.EndPoint   = New-Object System.Windows.Point(0, 1)
  [void]$lg.GradientStops.Add((New-Object System.Windows.Media.GradientStop((Col $topHex), 0.0)))
  [void]$lg.GradientStops.Add((New-Object System.Windows.Media.GradientStop((Col $midHex), 0.28)))
  [void]$lg.GradientStops.Add((New-Object System.Windows.Media.GradientStop((Col '#00FFFFFF'), 1.0)))
  return $lg
}

$script:palLight = @{
  cardBg         = Br '#FFFAF6F0'
  cardBgAcrylic  = Br '#36FAF6F0'
  acrylicTint    = [int]0x6AF0F6FA
  specularRim    = New-SpecularRim '#98FFFFFF' '#12FFFFFF'
  shadowColor    = Col '#24190F'
  shadowOp       = 0.19
  textDefault    = Br '#2C221B'
  labelText      = Br '#7A6A5C'
  placeholder    = Br '#9B8C7D'
  roleClaude     = Br '#C45A38'
  roleUser       = Br '#3468B5'
  divider        = Br '#18856D56'
  inputBg        = Br '#FFF8F3EC'
  inputBgAcrylic = Br '#42FAF6F0'
  inputFocusRim  = New-SpecularRim '#4AD97757' '#04D97757'
  pillBg         = Br '#1284694D'
  pillFg         = Br '#3A2D23'
  pillActBg      = Br '#2AD77757'
  pillActFg      = Br '#9B3C1D'
  tabTrack       = Br '#1384694D'
  tabActBg       = Br '#FFFFFFFF'
  tabActFg       = Br '#2C221B'
  swatchRing     = Br '#2C221B'
  lyricsBg       = Br '#01000000'
  dangerFg       = Br '#B83B2A'
  statusBg       = Br '#FFFAF6F0'
  thinkFg        = Br '#8A7968'
  slashFg        = Br '#B84A27'
  win11WinBg     = Br '#FFF5F2EE'
  win11WinBgAc   = Br '#38F5F3EF'
  win11SideBg    = Br '#FFECE8E2'
  win11CardBg    = Br '#FFFFFFFF'
  win11CardBgAc  = Br '#A8FFFFFF'
  win11CardBd    = Br '#14000000'
  win11NavActBg  = Br '#147A634C'
  win11NavActFg  = Br '#1E1A17'
}
$script:palDark = @{
  cardBg         = Br '#FF171820'
  cardBgAcrylic  = Br '#30161822'
  acrylicTint    = [int]0x74241A17
  specularRim    = New-SpecularRim '#2AFFFFFF' '#06FFFFFF'
  shadowColor    = Col '#000000'
  shadowOp       = 0.56
  textDefault    = Br '#F5F5F7'
  labelText      = Br '#9CA0AE'
  placeholder    = Br '#6E7282'
  roleClaude     = Br '#EB8C6C'
  roleUser       = Br '#82B3FF'
  divider        = Br '#14FFFFFF'
  inputBg        = Br '#FF1C1E28'
  inputBgAcrylic = Br '#3A1A1C26'
  inputFocusRim  = New-SpecularRim '#3CEB9272' '#05EB9272'
  pillBg         = Br '#14FFFFFF'
  pillFg         = Br '#E6E7EE'
  pillActBg      = Br '#3AD77757'
  pillActFg      = Br '#FFFFFF'
  tabTrack       = Br '#12FFFFFF'
  tabActBg       = Br '#2BFFFFFF'
  tabActFg       = Br '#FFFFFF'
  swatchRing     = Br '#FFFFFF'
  lyricsBg       = Br '#01000000'
  dangerFg       = Br '#FF8577'
  statusBg       = Br '#FF1A1C26'
  thinkFg        = Br '#9EA3B2'
  slashFg        = Br '#F49D7E'
  win11WinBg     = Br '#FF1E1F26'
  win11WinBgAc   = Br '#361B1C24'
  win11SideBg    = Br '#FF24252E'
  win11CardBg    = Br '#FF292A33'
  win11CardBgAc  = Br '#582B2D38'
  win11CardBd    = Br '#16FFFFFF'
  win11NavActBg  = Br '#18FFFFFF'
  win11NavActFg  = Br '#FFFFFF'
}

# ---- Windows Startup (Autostart) Registry Helpers ----
$script:runRegPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
function Get-AutostartEnabled {
  try {
    $v = (Get-ItemProperty -Path $script:runRegPath -Name 'ClaudePet' -ErrorAction SilentlyContinue).ClaudePet
    return (-not [string]::IsNullOrWhiteSpace($v))
  } catch { return $false }
}
function Set-AutostartEnabled([bool]$enable) {
  try {
    if ($enable) {
      $vbs = Join-Path $PSScriptRoot 'launch-silent.vbs'
      if (Test-Path $vbs) {
        Set-ItemProperty -Path $script:runRegPath -Name 'ClaudePet' -Value "wscript.exe //B `"$vbs`""
      } else {
        $sb = Join-Path $PSScriptRoot 'start-bubble.ps1'
        Set-ItemProperty -Path $script:runRegPath -Name 'ClaudePet' -Value "powershell.exe -NoProfile -STA -WindowStyle Hidden -File `"$sb`""
      }
    } else {
      Remove-ItemProperty -Path $script:runRegPath -Name 'ClaudePet' -ErrorAction SilentlyContinue
    }
  } catch {}
}

# ---- Native Windows 11 DWM Acrylic Backdrop Windows (zero-artifact rounded frosted glass!) ----
function New-AcrylicBackdropWindow([string]$title) {
  $w = New-Object System.Windows.Window
  $w.Title = $title
  $w.WindowStyle = 'None'
  $w.AllowsTransparency = $true
  $w.ResizeMode = 'NoResize'
  $w.ShowInTaskbar = $false
  $w.ShowActivated = $false
  $w.Topmost = $true
  $w.Background = [System.Windows.Media.Brushes]::Transparent
  $w.Width = 10; $w.Height = 10
  return $w
}
$script:winAcrylic1   = New-AcrylicBackdropWindow 'ClaudeWatchAcrylic1'
$script:winAcrylic2   = New-AcrylicBackdropWindow 'ClaudeWatchAcrylic2'
$script:winAcrylicSet = New-AcrylicBackdropWindow 'ClaudeWatchAcrylicSet'
$script:acrylicHwnd1   = [IntPtr]::Zero
$script:acrylicHwnd2   = [IntPtr]::Zero
$script:acrylicHwndSet = [IntPtr]::Zero
$script:winAcrylic1.Add_SourceInitialized({
  try {
    $script:acrylicHwnd1 = (New-Object System.Windows.Interop.WindowInteropHelper($script:winAcrylic1)).Handle
    [Win32Pet]::ApplyNativeAcrylic($script:acrylicHwnd1, [int]$script:pal.acrylicTint)
  } catch {}
})
$script:winAcrylic2.Add_SourceInitialized({
  try {
    $script:acrylicHwnd2 = (New-Object System.Windows.Interop.WindowInteropHelper($script:winAcrylic2)).Handle
    [Win32Pet]::ApplyNativeAcrylic($script:acrylicHwnd2, [int]$script:pal.acrylicTint)
  } catch {}
})
$script:winAcrylicSet.Add_SourceInitialized({
  try {
    $script:acrylicHwndSet = (New-Object System.Windows.Interop.WindowInteropHelper($script:winAcrylicSet)).Handle
    [Win32Pet]::ApplyNativeAcrylic($script:acrylicHwndSet, [int]$script:pal.acrylicTint)
  } catch {}
})

function Hide-SettingsAcrylic {
  try { if ($script:winAcrylicSet.IsVisible) { $script:winAcrylicSet.Hide() } } catch {}
}
function Sync-SettingsAcrylic {
  if ((-not [bool]$script:cfg.acrylic) -or $script:isHidden -or (-not $script:winSettings.IsVisible)) {
    Hide-SettingsAcrylic
    return
  }
  $script:winSettings.UpdateLayout()
  Place-AcrylicBehindElement $script:winAcrylicSet ([ref]$script:acrylicHwndSet) $script:settingsWinCard $script:winSettings $script:setHwnd
}

function Hide-AcrylicBackdrops {
  try { if ($script:winAcrylic1.IsVisible) { $script:winAcrylic1.Hide() } } catch {}
  try { if ($script:winAcrylic2.IsVisible) { $script:winAcrylic2.Hide() } } catch {}
  if (-not $script:winSettings.IsVisible) { Hide-SettingsAcrylic }
}

function Place-AcrylicBehindElement($acWin, [ref]$acHwndRef, $el, $hostWin, [IntPtr]$frontHwnd) {
  try {
    if ($null -eq $el -or $el.Visibility -ne 'Visible' -or (-not $hostWin.IsVisible) -or $el.ActualWidth -lt 20 -or $el.ActualHeight -lt 20) {
      if ($acWin.IsVisible) { $acWin.Hide() }
      return
    }
    $gen = $el.TransformToAncestor($hostWin)
    $pt = $gen.Transform((New-Object System.Windows.Point(0, 0)))
    $ax = $hostWin.Left + $pt.X + 0.5
    $ay = $hostWin.Top  + $pt.Y + 0.5
    $aw = [Math]::Max(12.0, $el.ActualWidth  - 1.0)
    $ah = [Math]::Max(12.0, $el.ActualHeight - 1.0)
    $acWin.Left = $ax; $acWin.Top = $ay; $acWin.Width = $aw; $acWin.Height = $ah
    if (-not $acWin.IsVisible) { $acWin.Show() }
    if ($acHwndRef.Value -eq [IntPtr]::Zero) {
      $acHwndRef.Value = (New-Object System.Windows.Interop.WindowInteropHelper($acWin)).Handle
    }
    if ($acHwndRef.Value -ne [IntPtr]::Zero) {
      [Win32Pet]::ApplyNativeAcrylic($acHwndRef.Value, [int]$script:pal.acrylicTint)
      if ($frontHwnd -ne [IntPtr]::Zero) {
        [Win32Pet]::PlaceDirectlyBehind($acHwndRef.Value, $frontHwnd)
      }
    }
  } catch {}
}

function Sync-AcrylicBackdrops {
  if ((-not [bool]$script:cfg.acrylic) -or $script:isHidden) {
    Hide-AcrylicBackdrops
    return
  }
  $used1 = $false; $used2 = $false
  if ($script:winMenu.IsVisible -and $script:menuCard.Visibility -eq 'Visible') {
    $script:winMenu.UpdateLayout()
    Place-AcrylicBehindElement $script:winAcrylic2 ([ref]$script:acrylicHwnd2) $script:menuCard $script:winMenu $script:menuHwnd
    $used2 = $true
  }
  if ($script:winBubble.IsVisible) {
    $script:winBubble.UpdateLayout()
    switch ($script:panelMode) {
      'chat' {
        if ($script:logCard.Visibility -eq 'Visible') {
          Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:logCard $script:winBubble $script:bubHwnd
          $used1 = $true
        }
        if (-not $used2) {
          Place-AcrylicBehindElement $script:winAcrylic2 ([ref]$script:acrylicHwnd2) $script:inputCard $script:winBubble $script:bubHwnd
          $used2 = $true
        }
      }
      'agents'   { Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:agentsPanel   $script:winBubble $script:bubHwnd; $used1 = $true }
      'tools'    { Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:toolsPanel    $script:winBubble $script:bubHwnd; $used1 = $true }
      'sessions' { Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:sessionsPanel $script:winBubble $script:bubHwnd; $used1 = $true }
      'wardrobe' { Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:wardrobePanel $script:winBubble $script:bubHwnd; $used1 = $true }
      'feed'     { Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:feedPanel     $script:winBubble $script:bubHwnd; $used1 = $true }
      'watch' {
        if ($script:liveStatusCard.Visibility -eq 'Visible') {
          Place-AcrylicBehindElement $script:winAcrylic1 ([ref]$script:acrylicHwnd1) $script:liveStatusCard $script:winBubble $script:bubHwnd
          $used1 = $true
        }
      }
    }
  }
  if (-not $used1 -and $script:winAcrylic1.IsVisible) { $script:winAcrylic1.Hide() }
  if (-not $used2 -and $script:winAcrylic2.IsVisible) { $script:winAcrylic2.Hide() }
  Sync-SettingsAcrylic
}

$script:isLightNow       = Resolve-IsLight
$script:pal              = if ($script:isLightNow) { $script:palLight } else { $script:palDark }
$script:lastThemePoll    = [DateTime]::UtcNow
$script:activeSetTab     = 'look'
$script:panelMode        = 'watch'
$script:toolSourceMode   = 'clip'   # 'clip' | 'screen'
$script:cachedClipText   = ''

$script:history          = New-Object System.Collections.ArrayList
$script:inlineThinkRow   = $null
$script:inlineThinkTb    = $null
$script:petHwnd          = [IntPtr]::Zero
$script:bubHwnd          = [IntPtr]::Zero
$script:menuHwnd         = [IntPtr]::Zero
$script:setHwnd          = [IntPtr]::Zero
$script:setWinPosInit    = $false
$script:setWinGen        = 0
$script:runningAgentCount = 0
$script:lastAgentsMtime  = 0
$script:lastAgentsPoll   = [DateTime]::MinValue
$script:lastTelMtime     = 0
$script:telemetry        = $null
$script:syncingToggles   = $false
$script:dockSide         = ''       # '' | 'left' | 'right'
$script:dockOffset       = 0.0
$script:dockTarget       = 0.0
$script:dockLeaveAt      = [DateTime]::MaxValue
$script:wardPage         = 0
$script:feedPage         = 0
$script:tryOnOutfit      = ''
$script:latestReleaseUrl = $script:RepoUrl
$script:lastOnlineTick   = [DateTime]::UtcNow
$script:lastOnlineSave   = [DateTime]::UtcNow
$script:nextBubbleAt     = [DateTime]::MinValue
$script:copyIconGeo      = 'M 3.2,3.2 L 8.2,3.2 L 8.2,9.2 L 3.2,9.2 Z M 1.2,6.8 L 1.2,1.2 L 6.2,1.2'
$script:checkIconGeo     = 'M 1.4,5.4 L 4.0,8.2 L 8.8,2.2'

function Copy-TextWithFeedback([string]$txt, $iconPath) {
  if ([string]::IsNullOrWhiteSpace($txt)) { return }
  try {
    [System.Windows.Clipboard]::SetText($txt)
    if ($null -ne $iconPath) {
      $iconPath.Data   = [System.Windows.Media.Geometry]::Parse($script:checkIconGeo)
      $iconPath.Stroke = Br '#48B872'
      $t = New-Object System.Windows.Threading.DispatcherTimer
      $t.Interval = [TimeSpan]::FromMilliseconds(1300)
      $pRef = $iconPath; $tRef = $t
      $t.Add_Tick({
        try {
          $tRef.Stop()
          $pRef.Data   = [System.Windows.Media.Geometry]::Parse($script:copyIconGeo)
          $pRef.Stroke = $script:pal.labelText
        } catch {}
      }.GetNewClosure())
      $t.Start()
    }
  } catch {}
}
$script:lastMtime          = 0
$script:lastStatusMtime    = 0
$script:lastUiCmdMtime     = 0
$script:lastVoiceStateTick = 0
$script:voiceRecording     = $false
$script:micBtnDownAt       = [DateTime]::MinValue
$script:micToggleLatched   = $false
$script:statusText         = ''
if (Test-Path $TextFile)              { try { $script:lastMtime          = (Get-Item $TextFile).LastWriteTimeUtc.Ticks } catch {} }
if (Test-Path $script:StatusFile)     { try { $script:lastStatusMtime    = (Get-Item $script:StatusFile).LastWriteTimeUtc.Ticks } catch {} }
if (Test-Path $script:UiCmdFile)      { try { $script:lastUiCmdMtime     = (Get-Item $script:UiCmdFile).LastWriteTimeUtc.Ticks } catch {} }
if (Test-Path $script:VoiceStateFile) { try { $script:lastVoiceStateTick = (Get-Item $script:VoiceStateFile).LastWriteTimeUtc.Ticks } catch {} }

function Send-VoiceCmd([string]$cmd) {
  try { [IO.File]::WriteAllText($script:VoiceCmdFile, "$([DateTime]::UtcNow.Ticks)|$cmd", $script:utf8NoBom) } catch {}
}

$script:shown            = $false
$script:currentText      = ''
$script:hideAt           = [DateTime]::MaxValue
$script:lastActivity     = [DateTime]::UtcNow
$script:lastDecayAt      = [DateTime]::UtcNow
$script:lastTypingTouch  = [DateTime]::MinValue
$script:clickThrough     = $false
$script:isHidden         = $false
$script:isExiting        = $false
$script:bubbleHovered    = $false
$script:petHovered       = $false
$script:bubbleGen        = 0
$script:fadeOutGen       = 0
$script:outGen           = 0
$script:drawerGen        = 0
$script:currentTailSide  = 'top-left'
$script:outTailSide      = 'top-left'
$script:previewIdx       = 0
$script:farewells = @(
  '先撤啦，有需要随时叫我。', '下次见，工作顺利。', '那我先去休息了，回头见。',
  '收工啦，记得适当歇会儿。', '先下线了，有事再喊我。', '回见，祝你今天顺心。',
  '我先退场了，随时待命。', '先溜啦，注意保护眼睛。', '拜拜，需要帮忙再唤我。',
  '今天就到这儿，下次见。', '先去充个电，回见。', '告辞，祝一切顺利。',
  '我先回托盘歇着了，再见。', '下班时间到，回头再聊。', '先隐退一步，有事随时呼叫。',
  '再会，愿你写代码零报错。'
)
$script:previewSamples = @(
  '无边框高光悬浮卡片与丝滑弹簧动效已就绪，点右上角 × 可手动关闭。',
  '右键可打开「工具」一键翻译总结，或打开「对话」像 /resume 一样切换历史会话。',
  '常驻长连接模式已开启，支持 /clear、/model、/effort、/cost 等全部指令。'
)

# ---- System Tray Icon ----
$script:trayIcon = $null
$script:trayMenu = $null

function New-ClaudeTrayIcon {
  $bmp = New-Object System.Drawing.Bitmap(32, 32)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.Clear([System.Drawing.Color]::Transparent)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None
  $bCoral = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 215, 119, 87))
  $bHi    = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 232, 147, 117))
  $bDark  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 35, 27, 24))
  $g.FillRectangle($bCoral, 4, 6, 24, 16); $g.FillRectangle($bCoral, 1, 13, 30, 5); $g.FillRectangle($bHi, 5, 6, 22, 2)
  $g.FillRectangle($bCoral, 5, 22, 3, 5); $g.FillRectangle($bCoral, 10, 22, 3, 5)
  $g.FillRectangle($bCoral, 19, 22, 3, 5); $g.FillRectangle($bCoral, 24, 22, 3, 5)
  $g.FillRectangle($bDark,  9, 10, 3, 5); $g.FillRectangle($bDark, 20, 10, 3, 5)
  $bCoral.Dispose(); $bHi.Dispose(); $bDark.Dispose(); $g.Dispose()
  $hIcon = $bmp.GetHicon()
  $ico = [System.Drawing.Icon]::FromHandle($hIcon).Clone()
  [void][Win32Pet]::DestroyIcon($hIcon); $bmp.Dispose()
  return $ico
}

function Bring-PetToFront([bool]$recenter = $false) {
  if ($script:isHidden) { Set-PetHidden $false }
  if ($script:clickThrough) { Set-Passthrough $false }
  if ($recenter) {
    $script:dockSide = ''
    $area = [System.Windows.SystemParameters]::WorkArea
    $script:petX = $area.Left + ($area.Width - $script:petCanvasW) * 0.55
    $script:petY = $area.Top  + ($area.Height - $script:petCanvasH) * 0.42
    Clamp-Pet
    $script:homeX = $script:petX; $script:homeY = $script:petY
    $script:cfg.petX = [math]::Round($script:petX); $script:cfg.petY = [math]::Round($script:petY)
    Save-Cfg
  } else {
    Clamp-Pet
  }
  if (-not $script:winPet.IsVisible) { $script:winPet.Show() }
  Update-PetPos
  $script:winPet.Topmost = $false; $script:winPet.Topmost = $true
  try { [Win32Pet]::KeepTopmost($script:petHwnd) } catch {}
  if ($script:winBubble.IsVisible) {
    $script:winBubble.Topmost = $false; $script:winBubble.Topmost = $true
    try { [Win32Pet]::KeepTopmost($script:bubHwnd) } catch {}
    Update-BubblePos
  }
  $script:lastActivity = [DateTime]::UtcNow
  Trigger-PetAnim 'hop' 0.65
  Log "bring to front recenter=$recenter pos=$([math]::Round($script:petX)),$([math]::Round($script:petY))"
}

function Rebuild-TrayMenu {
  if ($null -eq $script:trayMenu) { return }
  $script:trayMenu.Items.Clear()
  if ($script:isHidden) {
    $itEnable = $script:trayMenu.Items.Add('启用'); $itEnable.Add_Click({ try { Bring-PetToFront $false } catch {} })
    $itQuit   = $script:trayMenu.Items.Add('退出'); $itQuit.Add_Click({ try { Stop-And-Quit } catch {} })
  } else {
    ($script:trayMenu.Items.Add('唤出置顶')).Add_Click({ try { Bring-PetToFront $false } catch {} })
    ($script:trayMenu.Items.Add('回到屏幕中央')).Add_Click({ try { Bring-PetToFront $true } catch {} })
    [void]$script:trayMenu.Items.Add('-')
    $mTag = [string]$script:cfg.watchMode
    $mLabel = switch ($mTag) { 'reactive' { '响应回复' } 'game' { '游戏陪伴' } 'interval' { '定时观察' } default { '智能陪伴' } }
    $itMode = New-Object System.Windows.Forms.ToolStripMenuItem("模式：$mLabel")
    ($itMode.DropDownItems.Add('✦ 智能陪伴')).Add_Click({ try { $script:cfg.watchMode = 'smart';    Save-Cfg; Apply-Look; Rebuild-TrayMenu } catch {} })
    ($itMode.DropDownItems.Add('💬 响应回复')).Add_Click({ try { $script:cfg.watchMode = 'reactive'; Save-Cfg; Apply-Look; Rebuild-TrayMenu } catch {} })
    ($itMode.DropDownItems.Add('🎮 游戏陪伴 (10-20s)')).Add_Click({ try { $script:cfg.watchMode = 'game'; Save-Cfg; Apply-Look; Rebuild-TrayMenu } catch {} })
    [void]$script:trayMenu.Items.Add($itMode)
    $ttsLbl = if ($script:cfg.ttsEnabled) { '🔇 静音语音播报' } else { '🔊 开启语音播报' }
    ($script:trayMenu.Items.Add($ttsLbl)).Add_Click({
      try {
        $script:cfg.ttsEnabled = -not [bool]$script:cfg.ttsEnabled
        if (-not $script:cfg.ttsEnabled) { Send-VoiceCmd 'tts_stop' }
        Save-Cfg; Apply-Look; Rebuild-TrayMenu
      } catch {}
    })
    ($script:trayMenu.Items.Add('✂ 框选高清识图')).Add_Click({ try { Start-RegionSnip } catch {} })
    [void]$script:trayMenu.Items.Add('-')
    ($script:trayMenu.Items.Add('回复')).Add_Click({ try { Bring-PetToFront $false; Set-PanelMode 'chat' } catch {} })
    ($script:trayMenu.Items.Add('对话')).Add_Click({ try { Bring-PetToFront $false; Set-PanelMode 'sessions' } catch {} })
    ($script:trayMenu.Items.Add('⚡ 任务')).Add_Click({ try { Bring-PetToFront $false; Set-PanelMode 'agents' } catch {} })
    ($script:trayMenu.Items.Add('工具')).Add_Click({ try { Bring-PetToFront $false; Set-PanelMode 'tools' } catch {} })
    ($script:trayMenu.Items.Add('投喂')).Add_Click({ try { Bring-PetToFront $false; Set-PanelMode 'feed' } catch {} })
    ($script:trayMenu.Items.Add('换装')).Add_Click({ try { Bring-PetToFront $false; Set-PanelMode 'wardrobe' } catch {} })
    ($script:trayMenu.Items.Add('设置')).Add_Click({ try { Bring-PetToFront $false; Show-SettingsWindow } catch {} })
    [void]$script:trayMenu.Items.Add('-')
    ($script:trayMenu.Items.Add('隐身')).Add_Click({ try { Set-PetHidden $true } catch {} })
    ($script:trayMenu.Items.Add('退出')).Add_Click({ try { Stop-And-Quit } catch {} })
  }
}

$script:lastTrayDbl = [DateTime]::MinValue
function Init-TrayIcon {
  try {
    $script:trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $script:trayMenu.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5)
    Rebuild-TrayMenu
    $script:trayIcon = New-Object System.Windows.Forms.NotifyIcon
    $script:trayIcon.Icon = New-ClaudeTrayIcon
    $script:trayIcon.Text = 'ClaudePet — 运行中（单击唤出）'
    $script:trayIcon.ContextMenuStrip = $script:trayMenu
    $script:trayIcon.Visible = $true
    $script:trayIcon.Add_MouseClick({
      param($s, $e)
      try {
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
          Bring-PetToFront $false
        }
      } catch {}
    })
    $script:trayIcon.Add_DoubleClick({
      try {
        $now = [DateTime]::UtcNow
        if (($now - $script:lastTrayDbl).TotalMilliseconds -lt 450) { return }
        $script:lastTrayDbl = $now
        Bring-PetToFront $false
        if ($script:panelMode -ne 'chat') { Set-PanelMode 'chat' }
      } catch {}
    })
    Log 'tray icon ready'
  } catch { Log "ERR tray init: $($_.Exception.Message)" }
}
function Dispose-TrayIcon {
  try {
    if ($null -ne $script:trayIcon) { $script:trayIcon.Visible = $false; $script:trayIcon.Dispose(); $script:trayIcon = $null }
    if ($null -ne $script:trayMenu) { $script:trayMenu.Dispose(); $script:trayMenu = $null }
  } catch {}
}

# ---- iOS-Grade Nonlinear Animation Engine ----
function Fmt([double]$v) { return $v.ToString('0.##', $script:invCulture) }

function Start-EaseAnim($target, $prop, [double]$from, [double]$to, [int]$ms, [string]$curve = 'SwiftOut', [scriptblock]$onDone = $null) {
  $anim = New-Object System.Windows.Media.Animation.DoubleAnimation
  $anim.From = $from; $anim.To = $to
  $anim.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds($ms))
  switch ($curve) {
    'Spring' {
      $ease = New-Object System.Windows.Media.Animation.BackEase
      $ease.Amplitude = 0.16; $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
      $anim.EasingFunction = $ease
    }
    'SpringSoft' {
      $ease = New-Object System.Windows.Media.Animation.BackEase
      $ease.Amplitude = 0.10; $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
      $anim.EasingFunction = $ease
    }
    'InOut' {
      $ease = New-Object System.Windows.Media.Animation.CubicEase
      $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
      $anim.EasingFunction = $ease
    }
    default {
      # 'SwiftOut': iOS Quartic/Quintic crisp rapid-start silky settle!
      $ease = New-Object System.Windows.Media.Animation.QuarticEase
      $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
      $anim.EasingFunction = $ease
    }
  }
  if ($null -ne $onDone) { $anim.Add_Completed($onDone) }
  $target.BeginAnimation($prop, $anim)
}

function Get-CursorDip {
  $pt = New-Object Win32Pet+POINT
  [void][Win32Pet]::GetCursorPos([ref]$pt)
  try {
    $src = [System.Windows.PresentationSource]::FromVisual($script:winPet)
    if ($src -and $src.CompositionTarget) {
      return $src.CompositionTarget.TransformFromDevice.Transform((New-Object System.Windows.Point($pt.X, $pt.Y)))
    }
  } catch {}
  return (New-Object System.Windows.Point($pt.X, $pt.Y))
}

# Tighter architectural comic bubble radius (R = 14) with seamless curved speech tail
function Build-ComicBubbleGeometry([double]$totalW, [double]$totalH, [string]$placement) {
  $tl = 11.0; $w = $totalW; $h = $totalH
  if ($placement -eq 'top-left' -or $placement -eq 'top-right' -or $placement -eq 'bottom') { $h = [Math]::Max(32.0, $totalH - $tl) }
  else { $w = [Math]::Max(64.0, $totalW - $tl) }
  $r = [Math]::Min(14.0, [Math]::Min($w * 0.42, $h * 0.42)); $rS = Fmt $r

  if ($placement -eq 'top-left' -or $placement -eq 'top-right') {
    $tx = if ($placement -eq 'top-left') { [Math]::Max($r + 14, $w - $r - 18) } else { [Math]::Min($w - $r - 14, $r + 18) }
    $tipDx = if ($placement -eq 'top-left') { 6.5 } else { -6.5 }
    $x0 = $tx - 8.5; $x1 = $tx + 8.5
    if ($x0 -lt $r + 2) { $x0 = $r + 2; $x1 = $x0 + 17 }
    if ($x1 -gt $w - $r - 2) { $x1 = $w - $r - 2; $x0 = $x1 - 17 }
    $tipX = $tx + $tipDx
    $d = "M $(Fmt $r),0 L $(Fmt ($w - $r)),0 A $rS,$rS 0 0 1 $(Fmt $w),$(Fmt $r) " +
         "L $(Fmt $w),$(Fmt ($h - $r)) A $rS,$rS 0 0 1 $(Fmt ($w - $r)),$(Fmt $h) " +
         "L $(Fmt $x1),$(Fmt $h) Q $(Fmt ($x1 - 1)),$(Fmt ($h + 6.5)) $(Fmt $tipX),$(Fmt ($h + $tl)) " +
         "Q $(Fmt ($x0 + 4)),$(Fmt ($h + 5.5)) $(Fmt $x0),$(Fmt $h) " +
         "L $(Fmt $r),$(Fmt $h) A $rS,$rS 0 0 1 0,$(Fmt ($h - $r)) " +
         "L 0,$(Fmt $r) A $rS,$rS 0 0 1 $(Fmt $r),0 Z"
    return [System.Windows.Media.Geometry]::Parse($d)
  } elseif ($placement -eq 'bottom') {
    $y0 = $tl; $y1 = $tl + $h; $tx = $w * 0.5
    $x0 = [Math]::Max($r + 2, $tx - 8.5); $x1 = [Math]::Min($w - $r - 2, $tx + 8.5)
    $d = "M $(Fmt $r),$(Fmt $y0) L $(Fmt $x0),$(Fmt $y0) " +
         "Q $(Fmt ($x0 + 3)),$(Fmt ($y0 - 5.5)) $(Fmt ($tx + 2)),0 " +
         "Q $(Fmt ($x1 - 2)),$(Fmt ($y0 - 5.5)) $(Fmt $x1),$(Fmt $y0) " +
         "L $(Fmt ($w - $r)),$(Fmt $y0) A $rS,$rS 0 0 1 $(Fmt $w),$(Fmt ($y0 + $r)) " +
         "L $(Fmt $w),$(Fmt ($y1 - $r)) A $rS,$rS 0 0 1 $(Fmt ($w - $r)),$(Fmt $y1) " +
         "L $(Fmt $r),$(Fmt $y1) A $rS,$rS 0 0 1 0,$(Fmt ($y1 - $r)) " +
         "L 0,$(Fmt ($y0 + $r)) A $rS,$rS 0 0 1 $(Fmt $r),$(Fmt $y0) Z"
    return [System.Windows.Media.Geometry]::Parse($d)
  } elseif ($placement -eq 'left') {
    $ty = [Math]::Max($r + 12, [Math]::Min($h - $r - 12, $h * 0.52))
    $yA = [Math]::Max($r + 2, $ty - 8.0); $yB = [Math]::Min($h - $r - 2, $ty + 8.0)
    $d = "M $(Fmt $r),0 L $(Fmt ($w - $r)),0 A $rS,$rS 0 0 1 $(Fmt $w),$(Fmt $r) " +
         "L $(Fmt $w),$(Fmt $yA) Q $(Fmt ($w + 5.5)),$(Fmt ($yA + 3)) $(Fmt ($w + $tl)),$(Fmt ($ty + 3)) " +
         "Q $(Fmt ($w + 5.5)),$(Fmt ($yB - 1)) $(Fmt $w),$(Fmt $yB) " +
         "L $(Fmt $w),$(Fmt ($h - $r)) A $rS,$rS 0 0 1 $(Fmt ($w - $r)),$(Fmt $h) " +
         "L $(Fmt $r),$(Fmt $h) A $rS,$rS 0 0 1 0,$(Fmt ($h - $r)) " +
         "L 0,$(Fmt $r) A $rS,$rS 0 0 1 $(Fmt $r),0 Z"
    return [System.Windows.Media.Geometry]::Parse($d)
  } else {
    $xL = $tl; $xR = $tl + $w
    $ty = [Math]::Max($r + 12, [Math]::Min($h - $r - 12, $h * 0.52))
    $yA = [Math]::Max($r + 2, $ty - 8.0); $yB = [Math]::Min($h - $r - 2, $ty + 8.0)
    $d = "M $(Fmt ($xL + $r)),0 L $(Fmt ($xR - $r)),0 A $rS,$rS 0 0 1 $(Fmt $xR),$(Fmt $r) " +
         "L $(Fmt $xR),$(Fmt ($h - $r)) A $rS,$rS 0 0 1 $(Fmt ($xR - $r)),$(Fmt $h) " +
         "L $(Fmt ($xL + $r)),$(Fmt $h) A $rS,$rS 0 0 1 $(Fmt $xL),$(Fmt ($h - $r)) " +
         "L $(Fmt $xL),$(Fmt $yB) Q $(Fmt ($xL - 5.5)),$(Fmt ($yB - 1)) 0,$(Fmt ($ty + 3)) " +
         "Q $(Fmt ($xL - 5.5)),$(Fmt ($yA + 3)) $(Fmt $xL),$(Fmt $yA) " +
         "L $(Fmt $xL),$(Fmt $r) A $rS,$rS 0 0 1 $(Fmt ($xL + $r)),0 Z"
    return [System.Windows.Media.Geometry]::Parse($d)
  }
}

function Apply-PadForPlacement($padBorder, [string]$placement, [bool]$isLyrics) {
  if ($isLyrics) {
    $padBorder.Padding = [System.Windows.Thickness]::new(10, 5, 48, 5)
    if ($padBorder -eq $script:padCurrent) { $script:bubbleTopBtns.Margin = [System.Windows.Thickness]::new(0, 3, 2, 0) }
    return
  }
  switch ($placement) {
    'bottom' {
      $padBorder.Padding = [System.Windows.Thickness]::new(18, 23, 48, 12)
      if ($padBorder -eq $script:padCurrent) { $script:bubbleTopBtns.Margin = [System.Windows.Thickness]::new(0, 17, 7, 0) }
    }
    'left' {
      $padBorder.Padding = [System.Windows.Thickness]::new(18, 12, 58, 12)
      if ($padBorder -eq $script:padCurrent) { $script:bubbleTopBtns.Margin = [System.Windows.Thickness]::new(0, 6, 17, 0) }
    }
    'right' {
      $padBorder.Padding = [System.Windows.Thickness]::new(29, 12, 48, 12)
      if ($padBorder -eq $script:padCurrent) { $script:bubbleTopBtns.Margin = [System.Windows.Thickness]::new(0, 6, 7, 0) }
    }
    default {
      $padBorder.Padding = [System.Windows.Thickness]::new(18, 12, 48, 23)
      if ($padBorder -eq $script:padCurrent) { $script:bubbleTopBtns.Margin = [System.Windows.Thickness]::new(0, 6, 7, 0) }
    }
  }
}

function Refresh-ComicPath($pathEl, $padEl, [string]$placement, [bool]$isLyrics) {
  if ($isLyrics) { $pathEl.Data = $null; return }
  $w = $padEl.ActualWidth; $h = $padEl.ActualHeight
  if ($w -lt 20 -or $h -lt 20) { return }
  $pathEl.Data = Build-ComicBubbleGeometry $w $h $placement
}

# ---- Build Refined Claude Pet Sprite + Outfit Layer + Play Props ----
function New-Rect([System.Windows.Controls.Canvas]$canvas, [double]$x, [double]$y, [double]$w, [double]$h, $brush, [double]$radius = 0) {
  $r = New-Object System.Windows.Shapes.Rectangle
  $r.Width = $w; $r.Height = $h; $r.Fill = $brush; $r.IsHitTestVisible = $false
  if ($radius -gt 0) { $r.RadiusX = $radius; $r.RadiusY = $radius }
  [System.Windows.Controls.Canvas]::SetLeft($r, $x); [System.Windows.Controls.Canvas]::SetTop($r, $y)
  [void]$canvas.Children.Add($r); return $r
}

$cell = 6
$script:cell        = $cell
$script:spriteW     = 17 * $cell
$script:spriteH     = 10 * $cell
$script:petCanvasW  = 172
$script:petCanvasH  = 162
$script:spriteBaseX = 35
$script:spriteBaseY = 74

# Global Pet Scale (80% / 100% / 125%) + Edge-Dock Magnetic Peek TransformGroup
$script:petSizeScale = New-Object System.Windows.Media.ScaleTransform(1, 1, ($script:petCanvasW * 0.5), ($script:spriteBaseY + $script:spriteH))
$script:petDockMove  = New-Object System.Windows.Media.TranslateTransform(0, 0)
$petCanvasTg = New-Object System.Windows.Media.TransformGroup
[void]$petCanvasTg.Children.Add($script:petSizeScale)
[void]$petCanvasTg.Children.Add($script:petDockMove)
$script:petCanvas.RenderTransform = $petCanvasTg

function Apply-PetScale([bool]$animate = $true) {
  $sc = [double]$script:cfg.petScale
  if ($sc -lt 0.75 -or $sc -gt 1.35) { $sc = 1.0 }
  if ($animate) {
    Start-EaseAnim $script:petSizeScale ([System.Windows.Media.ScaleTransform]::ScaleXProperty) $script:petSizeScale.ScaleX $sc 240 'Spring'
    Start-EaseAnim $script:petSizeScale ([System.Windows.Media.ScaleTransform]::ScaleYProperty) $script:petSizeScale.ScaleY $sc 240 'Spring'
  } else {
    $script:petSizeScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
    $script:petSizeScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
    $script:petSizeScale.ScaleX = $sc; $script:petSizeScale.ScaleY = $sc
  }
}

$brBody      = Br '#D77757'
$brHighlight = Br '#E89375'
$brShade     = Br '#BA5D3F'
$brDark      = Br '#231B18'
$brBlush     = Br '#FF8B84'
$brShadow    = Br '#48000000'

$script:groundShadow = New-Object System.Windows.Shapes.Ellipse
$script:groundShadow.Width = 78; $script:groundShadow.Height = 12
$script:groundShadow.Fill = $brShadow; $script:groundShadow.IsHitTestVisible = $false
$shadowBlur = New-Object System.Windows.Media.Effects.BlurEffect; $shadowBlur.Radius = 6
$script:groundShadow.Effect = $shadowBlur
$script:shadowScale = New-Object System.Windows.Media.ScaleTransform(1, 1, 39, 6)
$script:groundShadow.RenderTransform = $script:shadowScale
[System.Windows.Controls.Canvas]::SetLeft($script:groundShadow, $script:spriteBaseX + 12)
[System.Windows.Controls.Canvas]::SetTop($script:groundShadow, $script:spriteBaseY + $script:spriteH - 3)
[void]$script:petCanvas.Children.Add($script:groundShadow)

# Subtle concentric voice/speech aura rings behind sprite (activates only during Mic recording or TTS playback!)
function New-AuraRing([double]$size) {
  $el = New-Object System.Windows.Shapes.Ellipse
  $el.Width = $size; $el.Height = $size; $el.StrokeThickness = 2.2
  $el.Stroke = Br '#D77757'; $el.Fill = [System.Windows.Media.Brushes]::Transparent
  $el.Opacity = 0; $el.IsHitTestVisible = $false
  $sc = New-Object System.Windows.Media.ScaleTransform(1, 1, ($size / 2), ($size / 2))
  $el.RenderTransform = $sc
  [System.Windows.Controls.Canvas]::SetLeft($el, $script:spriteBaseX + ($script:spriteW - $size) / 2)
  [System.Windows.Controls.Canvas]::SetTop($el,  $script:spriteBaseY + ($script:spriteH - $size) / 2 - 2)
  [void]$script:petCanvas.Children.Add($el)
  return @($el, $sc)
}
$a1 = New-AuraRing 108; $script:voiceAura1 = $a1[0]; $script:voiceAura1Sc = $a1[1]
$a2 = New-AuraRing 108; $script:voiceAura2 = $a2[0]; $script:voiceAura2Sc = $a2[1]

$script:sprite = New-Object System.Windows.Controls.Canvas
$script:sprite.Width = $script:spriteW; $script:sprite.Height = $script:spriteH
$script:sprite.Cursor = [System.Windows.Input.Cursors]::Hand
[System.Windows.Controls.Canvas]::SetLeft($script:sprite, $script:spriteBaseX)
[System.Windows.Controls.Canvas]::SetTop($script:sprite, $script:spriteBaseY)
$spriteShadow = New-Object System.Windows.Media.Effects.DropShadowEffect
$spriteShadow.BlurRadius = 10; $spriteShadow.ShadowDepth = 2; $spriteShadow.Opacity = 0.28; $spriteShadow.RenderingBias = 'Performance'
$script:sprite.Effect = $spriteShadow

$script:spriteScale = New-Object System.Windows.Media.ScaleTransform(1, 1, ($script:spriteW / 2), $script:spriteH)
$script:spriteRot   = New-Object System.Windows.Media.RotateTransform(0, ($script:spriteW / 2), ($script:spriteH * 0.45))
$script:spriteMove  = New-Object System.Windows.Media.TranslateTransform(0, 0)
$tg = New-Object System.Windows.Media.TransformGroup
[void]$tg.Children.Add($script:spriteScale); [void]$tg.Children.Add($script:spriteRot); [void]$tg.Children.Add($script:spriteMove)
$script:sprite.RenderTransform = $tg
[void]$script:petCanvas.Children.Add($script:sprite)

$script:petHit = New-Rect $script:sprite -4 -14 ($script:spriteW + 8) ($script:spriteH + 18) (Br '#01000000') 10
$script:petHit.IsHitTestVisible = $true

$script:legT = @()
foreach ($lx in @(2, 4, 12, 14)) {
  $lg = New-Rect $script:sprite ($lx * $cell) (7.8 * $cell) $cell (2.2 * $cell) $brBody 1.5
  $lt = New-Object System.Windows.Media.TranslateTransform(0, 0); $lg.RenderTransform = $lt; $script:legT += $lt
}
[void](New-Rect $script:sprite (2 * $cell) 0 (13 * $cell) (8 * $cell) $brBody 2)
[void](New-Rect $script:sprite 0 (4 * $cell) (17 * $cell) (2 * $cell) $brBody 2)
[void](New-Rect $script:sprite (2.5 * $cell) (0.3 * $cell) (12 * $cell) (0.65 * $cell) $brHighlight 1)
[void](New-Rect $script:sprite (2 * $cell) (7.25 * $cell) (13 * $cell) (0.75 * $cell) $brShade 1)

$script:faceGroup = New-Object System.Windows.Controls.Canvas
$script:faceGroup.Width = $script:spriteW; $script:faceGroup.Height = $script:spriteH; $script:faceGroup.IsHitTestVisible = $false
$script:faceShift = New-Object System.Windows.Media.TranslateTransform(0, 0); $script:faceGroup.RenderTransform = $script:faceShift
[void]$script:sprite.Children.Add($script:faceGroup)

$script:eyeL = New-Rect $script:faceGroup (4 * $cell) (2 * $cell) $cell (2 * $cell) $brDark 1.5
$script:eyeR = New-Rect $script:faceGroup (12 * $cell) (2 * $cell) $cell (2 * $cell) $brDark 1.5
$brGlint = Br '#CCFFFFFF'
$script:glintL = New-Rect $script:faceGroup (4.15 * $cell) (2.18 * $cell) (0.36 * $cell) (0.36 * $cell) $brGlint 1
$script:glintR = New-Rect $script:faceGroup (12.15 * $cell) (2.18 * $cell) (0.36 * $cell) (0.36 * $cell) $brGlint 1

$script:happyEyes = New-Object System.Windows.Controls.Canvas
$script:happyEyes.Visibility = 'Collapsed'; $script:happyEyes.IsHitTestVisible = $false
[void](New-Rect $script:happyEyes (3.6 * $cell) (2.9 * $cell) (0.55 * $cell) (0.55 * $cell) $brDark 1)
[void](New-Rect $script:happyEyes (4.15 * $cell) (2.35 * $cell) (0.7 * $cell) (0.55 * $cell) $brDark 1)
[void](New-Rect $script:happyEyes (4.85 * $cell) (2.9 * $cell) (0.55 * $cell) (0.55 * $cell) $brDark 1)
[void](New-Rect $script:happyEyes (11.6 * $cell) (2.9 * $cell) (0.55 * $cell) (0.55 * $cell) $brDark 1)
[void](New-Rect $script:happyEyes (12.15 * $cell) (2.35 * $cell) (0.7 * $cell) (0.55 * $cell) $brDark 1)
[void](New-Rect $script:happyEyes (12.85 * $cell) (2.9 * $cell) (0.55 * $cell) (0.55 * $cell) $brDark 1)
[void]$script:faceGroup.Children.Add($script:happyEyes)

$script:blushL = New-Rect $script:faceGroup (2.6 * $cell) (4.35 * $cell) (1.6 * $cell) (0.85 * $cell) $brBlush 3
$script:blushR = New-Rect $script:faceGroup (12.8 * $cell) (4.35 * $cell) (1.6 * $cell) (0.85 * $cell) $brBlush 3
$script:blushL.Opacity = 0; $script:blushR.Opacity = 0

$script:mouth = New-Rect $script:faceGroup (7.8 * $cell) (5.75 * $cell) (1.4 * $cell) (0.5 * $cell) $brDark 2
$script:mouth.Visibility = 'Collapsed'

$script:outfitLayer = New-Object System.Windows.Controls.Canvas
$script:outfitLayer.Width = $script:spriteW; $script:outfitLayer.Height = $script:spriteH; $script:outfitLayer.IsHitTestVisible = $false
[void]$script:sprite.Children.Add($script:outfitLayer)

function Render-Outfit([string]$id) {
  $script:outfitLayer.Children.Clear()
  $c = $script:cell

  # Reusable helpers for multi-part customization (all 4 legs/shoes + both arms/sleeves)
  $addShoes = {
    param($brMain, $brSole)
    foreach ($lx in @(2, 4, 12, 14)) {
      [void](New-Rect $script:outfitLayer ($lx * $c - 0.15 * $c) (8.85 * $c) (1.3 * $c) (1.15 * $c) $brMain 2)
      if ($null -ne $brSole) {
        [void](New-Rect $script:outfitLayer ($lx * $c - 0.15 * $c) (9.65 * $c) (1.3 * $c) (0.38 * $c) $brSole 1)
      }
    }
  }
  $addSleeves = {
    param($brArm, $brCuff)
    [void](New-Rect $script:outfitLayer (-0.1 * $c) (3.95 * $c) (2.15 * $c) (2.1 * $c) $brArm 2)
    [void](New-Rect $script:outfitLayer (14.95 * $c) (3.95 * $c) (2.15 * $c) (2.1 * $c) $brArm 2)
    if ($null -ne $brCuff) {
      [void](New-Rect $script:outfitLayer (1.6 * $c) (3.95 * $c) (0.45 * $c) (2.1 * $c) $brCuff 1)
      [void](New-Rect $script:outfitLayer (14.95 * $c) (3.95 * $c) (0.45 * $c) (2.1 * $c) $brCuff 1)
    }
  }

  switch ($id) {
    'gentleman' {
      $brHat = Br '#262832'; $brHatHi = Br '#3B3E4D'; $brGold = Br '#E8B84B'; $brBow = Br '#C93848'; $brBowC = Br '#9E2331'
      $brWhite = Br '#F7F7F7'; $brShoe = Br '#1D1F28'
      # Top hat + golden ribbon + monocle glint + bow tie + white gloves + black leather shoes
      [void](New-Rect $script:outfitLayer (3.2 * $c) (-0.8 * $c) (10.6 * $c) (1.0 * $c) $brHat 2)
      [void](New-Rect $script:outfitLayer (4.8 * $c) (-4.6 * $c) (7.4 * $c)  (4.0 * $c) $brHat 2)
      [void](New-Rect $script:outfitLayer (5.4 * $c) (-4.2 * $c) (1.6 * $c)  (3.2 * $c) $brHatHi 1)
      [void](New-Rect $script:outfitLayer (4.8 * $c) (-1.5 * $c) (7.4 * $c)  (0.75 * $c) $brGold 1)
      [void](New-Rect $script:outfitLayer (6.5 * $c) (6.9 * $c) (1.6 * $c) (1.25 * $c) $brBow 2)
      [void](New-Rect $script:outfitLayer (8.9 * $c) (6.9 * $c) (1.6 * $c) (1.25 * $c) $brBow 2)
      [void](New-Rect $script:outfitLayer (7.9 * $c) (7.1 * $c) (1.2 * $c) (0.9 * $c)  $brBowC 2)
      & $addSleeves $brWhite $brHat
      & $addShoes   $brShoe  $brGold
    }
    'cyber' {
      $brBand = Br '#2E3445'; $brCup = Br '#3B4257'; $brNeon = Br '#58C4F6'; $brLens = Br '#181A24'; $brShine = Br '#D8FFFFFF'; $brPink = Br '#FF5FA2'
      # Neon headset + visor sunglasses + neon wristbands + sneakers
      [void](New-Rect $script:outfitLayer (1.8 * $c) (-1.8 * $c) (13.4 * $c) (1.0 * $c) $brBand 3)
      [void](New-Rect $script:outfitLayer (1.3 * $c) (-1.3 * $c) (1.1 * $c)  (4.8 * $c) $brBand 2)
      [void](New-Rect $script:outfitLayer (14.6 * $c) (-1.3 * $c) (1.1 * $c) (4.8 * $c) $brBand 2)
      [void](New-Rect $script:outfitLayer (0.4 * $c) (1.4 * $c) (1.8 * $c) (3.0 * $c) $brCup 3)
      [void](New-Rect $script:outfitLayer (14.8 * $c) (1.4 * $c) (1.8 * $c) (3.0 * $c) $brCup 3)
      [void](New-Rect $script:outfitLayer (0.7 * $c) (2.1 * $c) (0.55 * $c) (1.6 * $c) $brNeon 1.5)
      [void](New-Rect $script:outfitLayer (15.75 * $c) (2.1 * $c) (0.55 * $c) (1.6 * $c) $brNeon 1.5)
      [void](New-Rect $script:outfitLayer (2.4 * $c) (1.85 * $c) (4.8 * $c) (2.3 * $c) $brLens 2)
      [void](New-Rect $script:outfitLayer (9.8 * $c) (1.85 * $c) (4.8 * $c) (2.3 * $c) $brLens 2)
      [void](New-Rect $script:outfitLayer (7.0 * $c) (2.35 * $c) (3.0 * $c) (0.7 * $c) $brLens 1)
      [void](New-Rect $script:outfitLayer (3.1 * $c) (2.25 * $c) (1.2 * $c) (0.45 * $c) $brShine 1)
      [void](New-Rect $script:outfitLayer (10.5 * $c) (2.25 * $c) (1.2 * $c) (0.45 * $c) $brShine 1)
      & $addSleeves $brBand $brNeon
      & $addShoes   $brCup  $brPink
    }
    'winter' {
      $brHat = Br '#F3EAE0'; $brRib = Br '#E0D2C2'; $brScarf = Br '#C84444'; $brScarfD = Br '#A53232'; $brStripe = Br '#F7E7C8'; $brBoot = Br '#8C5B3E'
      # Pom-pom knit beanie + red scarf + cozy mittens + snow boots
      [void](New-Rect $script:outfitLayer (7.2 * $c) (-4.6 * $c) (2.6 * $c) (1.8 * $c) $brHat 5)
      [void](New-Rect $script:outfitLayer (3.0 * $c) (-3.1 * $c) (11.0 * $c) (2.5 * $c) $brHat 5)
      [void](New-Rect $script:outfitLayer (2.3 * $c) (-1.1 * $c) (12.4 * $c) (1.3 * $c) $brRib 3)
      [void](New-Rect $script:outfitLayer (1.8 * $c) (6.4 * $c) (13.4 * $c) (1.65 * $c) $brScarf 3)
      [void](New-Rect $script:outfitLayer (11.4 * $c) (7.4 * $c) (2.3 * $c) (2.4 * $c) $brScarfD 2)
      [void](New-Rect $script:outfitLayer (11.4 * $c) (8.8 * $c) (2.3 * $c) (0.5 * $c) $brStripe 1)
      & $addSleeves $brScarf $brHat
      & $addShoes   $brBoot  $brHat
    }
    'royal' {
      $brGold = Br '#F4C542'; $brGoldD = Br '#D49E24'; $brRuby = Br '#E0425B'; $brGem = Br '#4EB5F0'; $brCape = Br '#8C2643'; $brWhite = Br '#FFF9EC'
      # Jeweled crown + royal cape + golden scepter + gold-trimmed boots
      [void](New-Rect $script:outfitLayer (4.4 * $c) (-1.5 * $c) (8.2 * $c) (1.7 * $c) $brGold 2)
      [void](New-Rect $script:outfitLayer (4.4 * $c) (-3.2 * $c) (1.8 * $c) (1.9 * $c) $brGold 1.5)
      [void](New-Rect $script:outfitLayer (7.5 * $c) (-3.8 * $c) (2.0 * $c) (2.5 * $c) $brGold 1.5)
      [void](New-Rect $script:outfitLayer (10.8 * $c) (-3.2 * $c) (1.8 * $c) (1.9 * $c) $brGold 1.5)
      [void](New-Rect $script:outfitLayer (4.4 * $c) (-0.3 * $c) (8.2 * $c) (0.55 * $c) $brGoldD 1)
      [void](New-Rect $script:outfitLayer (8.05 * $c) (-1.2 * $c) (0.9 * $c) (0.85 * $c) $brRuby 2)
      [void](New-Rect $script:outfitLayer (5.4 * $c) (-1.1 * $c) (0.75 * $c) (0.75 * $c) $brGem 2)
      [void](New-Rect $script:outfitLayer (10.85 * $c) (-1.1 * $c) (0.75 * $c) (0.75 * $c) $brGem 2)
      [void](New-Rect $script:outfitLayer (2.2 * $c) (6.9 * $c) (12.6 * $c) (1.15 * $c) $brCape 2)
      [void](New-Rect $script:outfitLayer (7.7 * $c) (6.8 * $c) (1.6 * $c) (1.4 * $c) $brGold 4)
      # Handheld golden scepter on right arm
      [void](New-Rect $script:outfitLayer (16.4 * $c) (0.8 * $c) (0.7 * $c) (6.2 * $c) $brGoldD 1)
      [void](New-Rect $script:outfitLayer (15.85 * $c) (-0.2 * $c) (1.8 * $c) (1.5 * $c) $brGold 4)
      [void](New-Rect $script:outfitLayer (16.3 * $c) (0.2 * $c) (0.9 * $c) (0.7 * $c) $brRuby 2)
      & $addSleeves $brCape  $brWhite
      & $addShoes   $brCape  $brGold
    }
    'wizard' {
      $brWiz = Br '#2D3566'; $brWizD = Br '#1D2248'; $brBand = Br '#F4C542'; $brStar = Br '#FFE270'; $brWood = Br '#7D4E2D'; $brOrb = Br '#7FE3FF'; $brAura = Br '#667FE3FF'
      # Starry pointed hat + floating arcane runes + starry eye sparkles + crystal orb staff + starry cloak trim
      [void](New-Rect $script:outfitLayer (1.4 * $c) (-0.8 * $c) (14.2 * $c) (1.15 * $c) $brWiz 3)
      [void](New-Rect $script:outfitLayer (4.0 * $c) (-2.6 * $c) (9.0 * $c)  (2.0 * $c) $brWiz 2)
      [void](New-Rect $script:outfitLayer (5.3 * $c) (-4.3 * $c) (6.4 * $c)  (2.0 * $c) $brWiz 2)
      [void](New-Rect $script:outfitLayer (6.8 * $c) (-5.6 * $c) (4.2 * $c)  (1.7 * $c) $brWizD 2)
      [void](New-Rect $script:outfitLayer (9.2 * $c) (-6.3 * $c) (2.8 * $c)  (1.2 * $c) $brWizD 2)
      [void](New-Rect $script:outfitLayer (4.0 * $c) (-1.45 * $c) (9.0 * $c) (0.75 * $c) $brBand 1)
      [void](New-Rect $script:outfitLayer (7.8 * $c) (-3.4 * $c) (1.15 * $c) (1.15 * $c) $brStar 2)
      [void](New-Rect $script:outfitLayer (5.2 * $c) (-2.6 * $c) (0.65 * $c) (0.65 * $c) $brOrb 2)
      [void](New-Rect $script:outfitLayer (11.1 * $c) (-2.8 * $c) (0.65 * $c) (0.65 * $c) $brStar 2)
      # Floating arcane rune dots around hat + golden star robe hem
      [void](New-Rect $script:outfitLayer (1.0 * $c) (-3.2 * $c) (0.8 * $c) (0.8 * $c) $brOrb 3)
      [void](New-Rect $script:outfitLayer (15.0 * $c) (-3.6 * $c) (0.8 * $c) (0.8 * $c) $brStar 3)
      [void](New-Rect $script:outfitLayer (2.4 * $c) (6.9 * $c) (12.2 * $c) (1.1 * $c) $brWiz 2)
      [void](New-Rect $script:outfitLayer (2.6 * $c) (7.6 * $c) (11.8 * $c) (0.4 * $c) $brBand 1)
      # Glowing golden star eye highlights
      [void](New-Rect $script:outfitLayer (4.15 * $c) (2.3 * $c) (0.7 * $c) (0.7 * $c) $brStar 2)
      [void](New-Rect $script:outfitLayer (12.15 * $c) (2.3 * $c) (0.7 * $c) (0.7 * $c) $brStar 2)
      # Crystal arcane staff with glowing aura halo
      [void](New-Rect $script:outfitLayer (16.4 * $c) (0.5 * $c) (0.65 * $c) (6.8 * $c) $brWood 1)
      [void](New-Rect $script:outfitLayer (15.2 * $c) (-1.3 * $c) (3.1 * $c) (3.1 * $c) $brAura 9)
      [void](New-Rect $script:outfitLayer (15.7 * $c) (-0.8 * $c) (2.1 * $c) (2.1 * $c) $brOrb 6)
      [void](New-Rect $script:outfitLayer (16.2 * $c) (-0.3 * $c) (1.0 * $c) (1.0 * $c) $brStar 3)
      & $addSleeves $brWiz  $brBand
      & $addShoes   $brWizD $brBand
    }
    'neko' {
      $brEar = Br '#D77757'; $brEarIn = Br '#FFA6BA'; $brHair = Br '#C66342'; $brWhisk = Br '#5A3A2E'; $brPaw = Br '#FFF8F4'; $brFish = Br '#6EC6FF'; $brFishD = Br '#3B8BC9'
      # Cute cat ears + ahoge hair tuft + cat whiskers + white kitty paws + handheld little blue fish!
      [void](New-Rect $script:outfitLayer (2.4 * $c) (-2.6 * $c) (3.0 * $c) (2.8 * $c) $brEar 3)
      [void](New-Rect $script:outfitLayer (3.1 * $c) (-1.8 * $c) (1.6 * $c) (1.7 * $c) $brEarIn 2)
      [void](New-Rect $script:outfitLayer (11.6 * $c) (-2.6 * $c) (3.0 * $c) (2.8 * $c) $brEar 3)
      [void](New-Rect $script:outfitLayer (12.3 * $c) (-1.8 * $c) (1.6 * $c) (1.7 * $c) $brEarIn 2)
      [void](New-Rect $script:outfitLayer (7.8 * $c) (-2.1 * $c) (1.1 * $c) (2.2 * $c) $brHair 3)
      [void](New-Rect $script:outfitLayer (8.5 * $c) (-2.5 * $c) (1.5 * $c) (0.8 * $c) $brHair 2)
      # Whiskers on both cheeks
      [void](New-Rect $script:outfitLayer (1.6 * $c) (3.7 * $c) (1.6 * $c) (0.3 * $c) $brWhisk 1)
      [void](New-Rect $script:outfitLayer (1.6 * $c) (4.4 * $c) (1.6 * $c) (0.3 * $c) $brWhisk 1)
      [void](New-Rect $script:outfitLayer (13.8 * $c) (3.7 * $c) (1.6 * $c) (0.3 * $c) $brWhisk 1)
      [void](New-Rect $script:outfitLayer (13.8 * $c) (4.4 * $c) (1.6 * $c) (0.3 * $c) $brWhisk 1)
      # Little fish prop on right arm
      [void](New-Rect $script:outfitLayer (15.4 * $c) (2.3 * $c) (2.6 * $c) (1.4 * $c) $brFish 4)
      [void](New-Rect $script:outfitLayer (17.7 * $c) (2.1 * $c) (0.9 * $c) (1.8 * $c) $brFishD 2)
      & $addSleeves $brPaw $brEarIn
      & $addShoes   $brPaw $brEarIn
    }
    'chef' {
      $brWhite = Br '#FAFAFA'; $brShad = Br '#E6E2DC'; $brRed = Br '#D64545'; $brGold = Br '#F4C542'; $brPan = Br '#525866'
      # Tall puffy chef toque + red neckerchief + golden spatula + white chef clogs
      [void](New-Rect $script:outfitLayer (4.0 * $c) (-1.2 * $c) (9.0 * $c) (1.4 * $c) $brShad 2)
      [void](New-Rect $script:outfitLayer (3.3 * $c) (-4.2 * $c) (3.8 * $c) (3.4 * $c) $brWhite 6)
      [void](New-Rect $script:outfitLayer (6.5 * $c) (-4.8 * $c) (4.0 * $c) (3.9 * $c) $brWhite 6)
      [void](New-Rect $script:outfitLayer (9.9 * $c) (-4.2 * $c) (3.8 * $c) (3.4 * $c) $brWhite 6)
      [void](New-Rect $script:outfitLayer (3.6 * $c) (6.9 * $c) (9.8 * $c) (1.0 * $c) $brRed 2)
      [void](New-Rect $script:outfitLayer (7.7 * $c) (7.4 * $c) (1.6 * $c) (1.5 * $c) $brRed 2)
      # Golden cooking spatula held on right
      [void](New-Rect $script:outfitLayer (16.3 * $c) (1.4 * $c) (0.65 * $c) (4.6 * $c) $brPan 1)
      [void](New-Rect $script:outfitLayer (15.5 * $c) (-0.4 * $c) (2.2 * $c) (2.0 * $c) $brGold 2)
      & $addSleeves $brWhite $brRed
      & $addShoes   $brWhite $brShad
    }
    'astro' {
      $brSuit = Br '#EEF2F7'; $brTrim = Br '#4A90E2'; $brVisor = Br '#556EC6FF'; $brRim = Br '#D2DAE4'; $brFlame = Br '#FF9A3C'; $brPlasma = Br '#6CE8FF'; $brRed = Br '#E85D4A'; $brGold = Br '#F5C443'
      # Orbital Saturn ring + twin antennas + glass helmet + jetpack glow + cyan-orange plasma boot flames!
      [void](New-Rect $script:outfitLayer (-0.6 * $c) (-1.3 * $c) (18.2 * $c) (0.65 * $c) (Br '#99F5C443') 3)
      [void](New-Rect $script:outfitLayer (8.2 * $c) (-4.8 * $c) (0.55 * $c) (2.6 * $c) $brRim 1)
      [void](New-Rect $script:outfitLayer (7.7 * $c) (-5.6 * $c) (1.55 * $c) (1.3 * $c) $brRed 4)
      [void](New-Rect $script:outfitLayer (1.5 * $c) (-2.3 * $c) (14.0 * $c) (9.4 * $c) $brVisor 8)
      [void](New-Rect $script:outfitLayer (1.5 * $c) (-2.3 * $c) (14.0 * $c) (0.8 * $c) $brSuit 3)
      [void](New-Rect $script:outfitLayer (1.5 * $c) (6.3 * $c) (14.0 * $c) (0.9 * $c) $brSuit 3)
      [void](New-Rect $script:outfitLayer (6.2 * $c) (6.45 * $c) (4.6 * $c) (0.6 * $c) $brTrim 2)
      [void](New-Rect $script:outfitLayer (2.7 * $c) (-1.0 * $c) (3.4 * $c) (0.65 * $c) (Br '#CCFFFFFF') 2)
      # Plasma jet flames beneath thruster boots
      foreach ($lx in @(2.9, 5.9, 10.9, 13.9)) {
        [void](New-Rect $script:outfitLayer ($lx * $c) (9.9 * $c) (1.1 * $c) (1.2 * $c) $brFlame 3)
        [void](New-Rect $script:outfitLayer (($lx + 0.25) * $c) (10.1 * $c) (0.6 * $c) (0.8 * $c) $brPlasma 2)
      }
      & $addSleeves $brSuit $brTrim
      & $addShoes   $brSuit $brFlame
    }
    'ninja' {
      $brHair = Br '#22242E'; $brRed = Br '#D93B3B'; $brCrimson = Br '#FF4D5A'; $brMetal = Br '#DCE3EE'; $brMask = Br '#252835'; $brWrap = Br '#F0F0F4'; $brGold = Br '#F5C443'
      # Spiky ninja hair + red headband with leaf metal plate + fluttering scarf tail + crimson glowing eye glints + DUAL kunai!
      [void](New-Rect $script:outfitLayer (2.4 * $c) (-2.2 * $c) (3.2 * $c) (2.3 * $c) $brHair 2)
      [void](New-Rect $script:outfitLayer (5.5 * $c) (-3.1 * $c) (3.8 * $c) (3.0 * $c) $brHair 2)
      [void](New-Rect $script:outfitLayer (9.2 * $c) (-2.7 * $c) (3.6 * $c) (2.6 * $c) $brHair 2)
      [void](New-Rect $script:outfitLayer (12.2 * $c) (-1.9 * $c) (2.6 * $c) (2.0 * $c) $brHair 2)
      [void](New-Rect $script:outfitLayer (2.0 * $c) (0.0 * $c) (13.0 * $c) (1.25 * $c) $brRed 1.5)
      [void](New-Rect $script:outfitLayer (6.0 * $c) (0.15 * $c) (5.0 * $c) (0.95 * $c) $brMetal 1.5)
      [void](New-Rect $script:outfitLayer (8.0 * $c) (0.4 * $c) (1.0 * $c) (0.45 * $c) $brHair 1)
      # Fluttering twin crimson headband ribbons
      [void](New-Rect $script:outfitLayer (14.8 * $c) (0.2 * $c) (2.8 * $c) (0.75 * $c) $brRed 2)
      [void](New-Rect $script:outfitLayer (15.4 * $c) (1.1 * $c) (2.6 * $c) (0.65 * $c) $brCrimson 2)
      # Glowing crimson Sharingan-style eye glints
      [void](New-Rect $script:outfitLayer (4.05 * $c) (2.35 * $c) (0.85 * $c) (0.85 * $c) $brCrimson 3)
      [void](New-Rect $script:outfitLayer (12.05 * $c) (2.35 * $c) (0.85 * $c) (0.85 * $c) $brCrimson 3)
      [void](New-Rect $script:outfitLayer (2.2 * $c) (4.8 * $c) (12.6 * $c) (2.8 * $c) $brMask 2)
      [void](New-Rect $script:outfitLayer (2.2 * $c) (6.9 * $c) (12.6 * $c) (0.7 * $c) $brRed 1.5)
      # Dual Kunai daggers (both left & right arms!)
      [void](New-Rect $script:outfitLayer (-0.6 * $c) (1.2 * $c) (1.2 * $c) (2.8 * $c) $brMetal 2)
      [void](New-Rect $script:outfitLayer (-0.3 * $c) (3.9 * $c) (0.6 * $c) (1.6 * $c) $brMask 1)
      [void](New-Rect $script:outfitLayer (-0.4 * $c) (5.3 * $c) (0.8 * $c) (0.8 * $c) $brGold 3)
      [void](New-Rect $script:outfitLayer (16.4 * $c) (1.2 * $c) (1.2 * $c) (2.8 * $c) $brMetal 2)
      [void](New-Rect $script:outfitLayer (16.7 * $c) (3.9 * $c) (0.6 * $c) (1.6 * $c) $brMask 1)
      [void](New-Rect $script:outfitLayer (16.6 * $c) (5.3 * $c) (0.8 * $c) (0.8 * $c) $brGold 3)
      & $addSleeves $brMask $brRed
      & $addShoes   $brMask $brWrap
    }
    'pirate' {
      $brHat = Br '#221C20'; $brGold = Br '#F5C443'; $brGoldD = Br '#D49B24'; $brPlume = Br '#E03E4E'; $brPlumeHi = Br '#FF7684'; $brSkull = Br '#FFF8EC'; $brPatch = Br '#181619'; $brBoot = Br '#5A361E'; $brSash = Br '#B52B3B'
      # Grand Captain Tricorne with royal crimson plume + golden trim + skull emblem + eyepatch + crimson-gold captain sash + GOLDEN hook!
      [void](New-Rect $script:outfitLayer (12.0 * $c) (-5.4 * $c) (2.4 * $c) (3.0 * $c) $brPlume 6)
      [void](New-Rect $script:outfitLayer (13.3 * $c) (-5.8 * $c) (2.0 * $c) (1.8 * $c) $brPlumeHi 5)
      [void](New-Rect $script:outfitLayer (0.8 * $c) (-1.2 * $c) (15.4 * $c) (1.4 * $c) $brHat 3)
      [void](New-Rect $script:outfitLayer (3.3 * $c) (-4.1 * $c) (10.4 * $c) (3.3 * $c) $brHat 4)
      [void](New-Rect $script:outfitLayer (1.2 * $c) (-0.25 * $c) (14.6 * $c) (0.55 * $c) $brGold 1.5)
      [void](New-Rect $script:outfitLayer (3.8 * $c) (-3.6 * $c) (9.4 * $c) (0.4 * $c) $brGoldD 1)
      [void](New-Rect $script:outfitLayer (7.3 * $c) (-3.0 * $c) (2.4 * $c) (1.8 * $c) $brSkull 3)
      [void](New-Rect $script:outfitLayer (6.7 * $c) (-1.6 * $c) (3.6 * $c) (0.45 * $c) $brGold 1)
      # Pirate eyepatch + crimson-gold captain coat sash
      [void](New-Rect $script:outfitLayer (2.2 * $c) (1.6 * $c) (12.6 * $c) (0.55 * $c) $brPatch 1)
      [void](New-Rect $script:outfitLayer (10.8 * $c) (1.65 * $c) (3.3 * $c) (2.7 * $c) $brPatch 3)
      [void](New-Rect $script:outfitLayer (2.2 * $c) (6.7 * $c) (12.6 * $c) (1.3 * $c) $brSash 2)
      [void](New-Rect $script:outfitLayer (7.5 * $c) (6.6 * $c) (2.0 * $c) (1.5 * $c) $brGold 2)
      # Shiny GOLDEN pirate hook on right arm + captain cuff on left
      [void](New-Rect $script:outfitLayer (-0.2 * $c) (3.8 * $c) (2.3 * $c) (2.3 * $c) $brSash 2)
      [void](New-Rect $script:outfitLayer (0.2 * $c) (4.0 * $c) (0.7 * $c) (1.9 * $c) $brGold 1)
      [void](New-Rect $script:outfitLayer (15.0 * $c) (3.8 * $c) (2.1 * $c) (2.2 * $c) $brBoot 2)
      [void](New-Rect $script:outfitLayer (16.9 * $c) (3.5 * $c) (1.5 * $c) (0.75 * $c) $brGold 2)
      [void](New-Rect $script:outfitLayer (17.7 * $c) (1.8 * $c) (0.75 * $c) (2.4 * $c) $brGold 2)
      [void](New-Rect $script:outfitLayer (16.8 * $c) (1.6 * $c) (1.4 * $c) (0.65 * $c) $brGoldD 2)
      & $addShoes $brBoot $brGold
    }
    'mecha' {
      $brArm = Br '#F0F4FA'; $brArmD = Br '#CBD5E6'; $brBlue = Br '#2B6CE0'; $brGold = Br '#FFD04D'; $brGoldD = Br '#E09F1F'; $brGlow = Br '#42F5FF'; $brWing = Br '#7742F5FF'; $brWingIn = Br '#BB99FAFF'; $brRed = Br '#E53E4E'; $brSaber = Br '#FF5CA8'
      # LEGENDARY GUNDAM (380分): Twin cyan energy wings + sculpted golden V-fin + emerald sensor + arc core + beam saber + plasma boot jets!
      # Twin translucent energy wings behind shoulders
      [void](New-Rect $script:outfitLayer (-3.2 * $c) (-1.8 * $c) (4.4 * $c) (5.6 * $c) $brWing 5)
      [void](New-Rect $script:outfitLayer (-2.2 * $c) (-0.6 * $c) (2.8 * $c) (3.6 * $c) $brWingIn 4)
      [void](New-Rect $script:outfitLayer (15.8 * $c) (-1.8 * $c) (4.4 * $c) (5.6 * $c) $brWing 5)
      [void](New-Rect $script:outfitLayer (16.4 * $c) (-0.6 * $c) (2.8 * $c) (3.6 * $c) $brWingIn 4)
      # Gundam crest helmet + emerald sensor gem + layered golden V-fin
      [void](New-Rect $script:outfitLayer (3.0 * $c) (-1.7 * $c) (11.0 * $c) (1.8 * $c) $brArm 2.5)
      [void](New-Rect $script:outfitLayer (3.4 * $c) (-0.4 * $c) (10.2 * $c) (0.5 * $c) $brArmD 1)
      [void](New-Rect $script:outfitLayer (7.5 * $c) (-2.6 * $c) (2.0 * $c) (2.2 * $c) $brRed 2)
      [void](New-Rect $script:outfitLayer (8.05 * $c) (-2.3 * $c) (0.9 * $c) (0.9 * $c) $brGlow 2)
      [void](New-Rect $script:outfitLayer (2.4 * $c) (-4.2 * $c) (5.4 * $c) (0.95 * $c) $brGold 2)
      [void](New-Rect $script:outfitLayer (9.2 * $c) (-4.2 * $c) (5.4 * $c) (0.95 * $c) $brGold 2)
      [void](New-Rect $script:outfitLayer (3.8 * $c) (-3.1 * $c) (3.8 * $c) (0.65 * $c) $brGoldD 1.5)
      [void](New-Rect $script:outfitLayer (9.4 * $c) (-3.1 * $c) (3.8 * $c) (0.65 * $c) $brGoldD 1.5)
      # Glowing cyan dual-optic visor
      [void](New-Rect $script:outfitLayer (2.3 * $c) (1.85 * $c) (12.4 * $c) (2.3 * $c) (Br '#E2162034') 2.5)
      [void](New-Rect $script:outfitLayer (3.3 * $c) (2.35 * $c) (4.2 * $c) (1.2 * $c) $brGlow 2)
      [void](New-Rect $script:outfitLayer (9.5 * $c) (2.35 * $c) (4.2 * $c) (1.2 * $c) $brGlow 2)
      # Chest armor plate + glowing cyan Arc Reactor core
      [void](New-Rect $script:outfitLayer (4.8 * $c) (6.4 * $c) (7.4 * $c) (1.55 * $c) $brBlue 2.5)
      [void](New-Rect $script:outfitLayer (7.4 * $c) (6.65 * $c) (2.2 * $c) (1.05 * $c) $brGlow 3)
      [void](New-Rect $script:outfitLayer (5.4 * $c) (6.75 * $c) (1.4 * $c) (0.85 * $c) $brGold 1.5)
      [void](New-Rect $script:outfitLayer (10.2 * $c) (6.75 * $c) (1.4 * $c) (0.85 * $c) $brGold 1.5)
      # Glowing magenta-white Beam Saber held in right hand!
      [void](New-Rect $script:outfitLayer (16.4 * $c) (3.8 * $c) (0.9 * $c) (2.1 * $c) $brArm 1.5)
      [void](New-Rect $script:outfitLayer (16.1 * $c) (-3.2 * $c) (1.5 * $c) (7.2 * $c) (Br '#77FF5CA8') 4)
      [void](New-Rect $script:outfitLayer (16.5 * $c) (-2.8 * $c) (0.7 * $c) (6.7 * $c) $brSaber 2)
      [void](New-Rect $script:outfitLayer (16.7 * $c) (-2.4 * $c) (0.32 * $c) (6.0 * $c) (Br '#FFFFFFFF') 1)
      # Dual plasma thruster cones under armored boots
      foreach ($lx in @(2.9, 5.9, 10.9, 13.9)) {
        [void](New-Rect $script:outfitLayer ($lx * $c) (9.8 * $c) (1.2 * $c) (1.4 * $c) $brGlow 3)
        [void](New-Rect $script:outfitLayer (($lx + 0.3) * $c) (10.1 * $c) (0.6 * $c) (1.0 * $c) $brGold 2)
      }
      & $addSleeves $brArm  $brGold
      & $addShoes   $brBlue $brGlow
    }
    default {
      # Scene micro-accessory: in Game Companion mode on classic outfit, wear lightweight gaming headset!
      if ([string]$script:cfg.watchMode -eq 'game') {
        $brBand = Br '#2E3445'; $brCup = Br '#3B4257'; $brLed = Br '#58C4F6'
        [void](New-Rect $script:outfitLayer (2.0 * $c) (-1.4 * $c) (13.0 * $c) (0.85 * $c) $brBand 3)
        [void](New-Rect $script:outfitLayer (1.4 * $c) (-1.0 * $c) (0.95 * $c) (4.2 * $c)  $brBand 2)
        [void](New-Rect $script:outfitLayer (14.65 * $c) (-1.0 * $c) (0.95 * $c) (4.2 * $c) $brBand 2)
        [void](New-Rect $script:outfitLayer (0.5 * $c) (1.6 * $c) (1.6 * $c) (2.8 * $c) $brCup 3)
        [void](New-Rect $script:outfitLayer (14.9 * $c) (1.6 * $c) (1.6 * $c) (2.8 * $c) $brCup 3)
        [void](New-Rect $script:outfitLayer (0.75 * $c) (2.2 * $c) (0.48 * $c) (1.5 * $c) $brLed 1.5)
        [void](New-Rect $script:outfitLayer (15.77 * $c) (2.2 * $c) (0.48 * $c) (1.5 * $c) $brLed 1.5)
      }
    }
  }
}

$script:particleLayer = New-Object System.Windows.Controls.Canvas
$script:particleLayer.Width = $script:petCanvasW; $script:particleLayer.Height = $script:petCanvasH; $script:particleLayer.IsHitTestVisible = $false
[void]$script:petCanvas.Children.Add($script:particleLayer)
$script:particles = New-Object System.Collections.ArrayList

$script:propBall = New-Object System.Windows.Shapes.Ellipse
$script:propBall.Width = 14; $script:propBall.Height = 14; $script:propBall.Fill = Br '#FFD24C'; $script:propBall.Stroke = Br '#D77757'; $script:propBall.StrokeThickness = 2
$script:propBall.Visibility = 'Collapsed'; $script:propBall.IsHitTestVisible = $false
[void]$script:particleLayer.Children.Add($script:propBall)

$script:propButterfly = New-Object System.Windows.Controls.TextBlock
$script:propButterfly.Text = '🦋'; $script:propButterfly.FontSize = 15; $script:propButterfly.Visibility = 'Collapsed'; $script:propButterfly.IsHitTestVisible = $false
[void]$script:particleLayer.Children.Add($script:propButterfly)

$script:propFood = New-Object System.Windows.Controls.TextBlock
$script:propFood.Text = '🍙'; $script:propFood.FontSize = 20; $script:propFood.Visibility = 'Collapsed'; $script:propFood.IsHitTestVisible = $false
$script:propFoodScale = New-Object System.Windows.Media.ScaleTransform(1, 1, 10, 10); $script:propFood.RenderTransform = $script:propFoodScale
[void]$script:particleLayer.Children.Add($script:propFood)

$script:hoverStatPill = New-Object System.Windows.Controls.Border
$script:hoverStatPill.CornerRadius = New-Object System.Windows.CornerRadius(8)
$script:hoverStatPill.Padding = [System.Windows.Thickness]::new(8, 2.5, 8, 2.5)
$script:hoverStatPill.Visibility = 'Collapsed'; $script:hoverStatPill.IsHitTestVisible = $false
$hsEff = New-Object System.Windows.Media.Effects.DropShadowEffect; $hsEff.BlurRadius = 12; $hsEff.ShadowDepth = 3; $hsEff.Opacity = 0.2; $script:hoverStatPill.Effect = $hsEff
$script:hoverStatTxt = New-Object System.Windows.Controls.TextBlock
$script:hoverStatTxt.FontSize = 10.5; $script:hoverStatTxt.FontWeight = 'SemiBold'
$script:hoverStatTxt.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
$script:hoverStatPill.Child = $script:hoverStatTxt
[System.Windows.Controls.Canvas]::SetLeft($script:hoverStatPill, $script:spriteBaseX + 4)
[System.Windows.Controls.Canvas]::SetTop($script:hoverStatPill, $script:spriteBaseY + $script:spriteH + 6)
[void]$script:particleLayer.Children.Add($script:hoverStatPill)

# Drag-and-drop file receiving hint pill above pet
$script:dropHintPill = New-Object System.Windows.Controls.Border
$script:dropHintPill.CornerRadius = New-Object System.Windows.CornerRadius(9)
$script:dropHintPill.Padding = [System.Windows.Thickness]::new(10, 4, 10, 4)
$script:dropHintPill.Background = Br '#E8D77757'
$script:dropHintPill.Visibility = 'Collapsed'; $script:dropHintPill.IsHitTestVisible = $false
$dhEff = New-Object System.Windows.Media.Effects.DropShadowEffect; $dhEff.BlurRadius = 14; $dhEff.ShadowDepth = 3; $dhEff.Opacity = 0.25; $script:dropHintPill.Effect = $dhEff
$dhTxt = New-Object System.Windows.Controls.TextBlock
$dhTxt.Text = '📎 松手丢给我'; $dhTxt.Foreground = [System.Windows.Media.Brushes]::White; $dhTxt.FontSize = 11.5; $dhTxt.FontWeight = 'SemiBold'
$dhTxt.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
$script:dropHintPill.Child = $dhTxt
[System.Windows.Controls.Canvas]::SetLeft($script:dropHintPill, $script:spriteBaseX + 6)
[System.Windows.Controls.Canvas]::SetTop($script:dropHintPill, $script:spriteBaseY - 30)
[void]$script:particleLayer.Children.Add($script:dropHintPill)

$script:thinkDots = New-Object System.Windows.Controls.StackPanel
$script:thinkDots.Orientation = 'Horizontal'; $script:thinkDots.Visibility = 'Collapsed'; $script:thinkDots.IsHitTestVisible = $false
$script:thinkDotEl = @()
for ($i = 0; $i -lt 3; $i++) {
  $d = New-Object System.Windows.Shapes.Ellipse; $d.Width = 6; $d.Height = 6; $d.Fill = Br '#D77757'; $d.Margin = [System.Windows.Thickness]::new(2.5, 0, 2.5, 0)
  $dt = New-Object System.Windows.Media.TranslateTransform(0, 0); $d.RenderTransform = $dt
  [void]$script:thinkDots.Children.Add($d); $script:thinkDotEl += $dt
}
[System.Windows.Controls.Canvas]::SetLeft($script:thinkDots, $script:spriteBaseX + 34); [System.Windows.Controls.Canvas]::SetTop($script:thinkDots, 24)
[void]$script:particleLayer.Children.Add($script:thinkDots)

# Floating Butler Active-Agent Pulse Badge beside pet head when background Agents are running
$script:agentWorkBadge = New-Object System.Windows.Controls.Border
$script:agentWorkBadge.Width = 22; $script:agentWorkBadge.Height = 22
$script:agentWorkBadge.CornerRadius = New-Object System.Windows.CornerRadius(11)
$script:agentWorkBadge.Background = Br '#ECE09B3D'
$script:agentWorkBadge.Visibility = 'Collapsed'; $script:agentWorkBadge.IsHitTestVisible = $false
$awbEff = New-Object System.Windows.Media.Effects.DropShadowEffect; $awbEff.BlurRadius = 10; $awbEff.ShadowDepth = 2; $awbEff.Opacity = 0.28; $script:agentWorkBadge.Effect = $awbEff
$awbTxt = New-Object System.Windows.Controls.TextBlock; $awbTxt.Text = '⚡'; $awbTxt.FontSize = 11.5; $awbTxt.Foreground = [System.Windows.Media.Brushes]::White; $awbTxt.HorizontalAlignment = 'Center'; $awbTxt.VerticalAlignment = 'Center'
$script:agentWorkBadge.Child = $awbTxt
$script:agentWorkMove = New-Object System.Windows.Media.TranslateTransform(0, 0)
$script:agentWorkBadge.RenderTransform = $script:agentWorkMove
[System.Windows.Controls.Canvas]::SetLeft($script:agentWorkBadge, $script:spriteBaseX - 6)
[System.Windows.Controls.Canvas]::SetTop($script:agentWorkBadge,  $script:spriteBaseY - 12)
[void]$script:particleLayer.Children.Add($script:agentWorkBadge)

function Spawn-Particle([string]$glyph, [string]$hex, [double]$x, [double]$y, [double]$vx, [double]$vy, [double]$size = 14, [double]$life = 1.2) {
  if ($script:particles.Count -ge 14) { return }
  $tb = New-Object System.Windows.Controls.TextBlock
  $tb.Text = $glyph; $tb.Foreground = Br $hex; $tb.FontSize = $size; $tb.FontWeight = 'Bold'
  $tb.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Symbol, Microsoft YaHei UI'; $tb.IsHitTestVisible = $false
  $eff = New-Object System.Windows.Media.Effects.DropShadowEffect; $eff.BlurRadius = 6; $eff.ShadowDepth = 0; $eff.Opacity = 0.45; $eff.Color = [System.Windows.Media.Colors]::Black; $tb.Effect = $eff
  [System.Windows.Controls.Canvas]::SetLeft($tb, $x); [System.Windows.Controls.Canvas]::SetTop($tb, $y)
  [void]$script:particleLayer.Children.Add($tb)
  [void]$script:particles.Add([pscustomobject]@{ el = $tb; x = $x; y = $y; vx = $vx; vy = $vy; age = 0.0; life = $life; sway = (Get-Random -Minimum -14 -Maximum 15) * 0.1 })
}

# ---- Face Helpers ----
$script:eyeMode = 'open'
function Set-EyeMode([string]$mode) {
  if ($script:eyeMode -eq $mode) { return }
  $script:eyeMode = $mode; $c = $script:cell
  if ($mode -eq 'happy') {
    $script:eyeL.Visibility = 'Collapsed'; $script:eyeR.Visibility = 'Collapsed'; $script:glintL.Visibility = 'Collapsed'; $script:glintR.Visibility = 'Collapsed'; $script:happyEyes.Visibility = 'Visible'
  } elseif ($mode -eq 'closed') {
    $script:happyEyes.Visibility = 'Collapsed'; $script:eyeL.Visibility = 'Visible'; $script:eyeR.Visibility = 'Visible'; $script:glintL.Visibility = 'Collapsed'; $script:glintR.Visibility = 'Collapsed'
    $script:eyeL.Width = 1.25 * $c; $script:eyeL.Height = 0.45 * $c; $script:eyeR.Width = 1.25 * $c; $script:eyeR.Height = 0.45 * $c
    [System.Windows.Controls.Canvas]::SetLeft($script:eyeL, 3.88 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeL, 3.45 * $c)
    [System.Windows.Controls.Canvas]::SetLeft($script:eyeR, 11.88 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeR, 3.45 * $c)
  } elseif ($mode -eq 'wink') {
    $script:happyEyes.Visibility = 'Collapsed'; $script:eyeL.Visibility = 'Visible'; $script:eyeR.Visibility = 'Visible'; $script:glintL.Visibility = 'Visible'; $script:glintR.Visibility = 'Collapsed'
    $script:eyeL.Width = $c; $script:eyeL.Height = 2 * $c; [System.Windows.Controls.Canvas]::SetLeft($script:eyeL, 4 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeL, 2 * $c)
    $script:eyeR.Width = 1.25 * $c; $script:eyeR.Height = 0.45 * $c; [System.Windows.Controls.Canvas]::SetLeft($script:eyeR, 11.88 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeR, 3.35 * $c)
  } elseif ($mode -eq 'wide') {
    $script:happyEyes.Visibility = 'Collapsed'; $script:eyeL.Visibility = 'Visible'; $script:eyeR.Visibility = 'Visible'; $script:glintL.Visibility = 'Visible'; $script:glintR.Visibility = 'Visible'
    $script:eyeL.Width = 1.25 * $c; $script:eyeL.Height = 2.35 * $c; $script:eyeR.Width = 1.25 * $c; $script:eyeR.Height = 2.35 * $c
    [System.Windows.Controls.Canvas]::SetLeft($script:eyeL, 3.88 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeL, 1.8 * $c)
    [System.Windows.Controls.Canvas]::SetLeft($script:eyeR, 11.88 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeR, 1.8 * $c)
  } else {
    $script:happyEyes.Visibility = 'Collapsed'; $script:eyeL.Visibility = 'Visible'; $script:eyeR.Visibility = 'Visible'; $script:glintL.Visibility = 'Visible'; $script:glintR.Visibility = 'Visible'
    $script:eyeL.Width = $c; $script:eyeL.Height = 2 * $c; $script:eyeR.Width = $c; $script:eyeR.Height = 2 * $c
    [System.Windows.Controls.Canvas]::SetLeft($script:eyeL, 4 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeL, 2 * $c)
    [System.Windows.Controls.Canvas]::SetLeft($script:eyeR, 12 * $c); [System.Windows.Controls.Canvas]::SetTop($script:eyeR, 2 * $c)
  }
}

$script:mouthMode = 'none'
function Set-MouthMode([string]$mode) {
  if ($script:mouthMode -eq $mode) { return }
  $script:mouthMode = $mode; $c = $script:cell
  if ($mode -eq 'none') { $script:mouth.Visibility = 'Collapsed' }
  elseif ($mode -eq 'open') { $script:mouth.Visibility = 'Visible'; $script:mouth.Width = 1.45 * $c; $script:mouth.Height = 1.05 * $c; [System.Windows.Controls.Canvas]::SetLeft($script:mouth, 7.77 * $c); [System.Windows.Controls.Canvas]::SetTop($script:mouth, 5.45 * $c) }
  elseif ($mode -eq 'mid')  { $script:mouth.Visibility = 'Visible'; $script:mouth.Width = 1.3 * $c;  $script:mouth.Height = 0.55 * $c; [System.Windows.Controls.Canvas]::SetLeft($script:mouth, 7.85 * $c); [System.Windows.Controls.Canvas]::SetTop($script:mouth, 5.7 * $c) }
  elseif ($mode -eq 'o')    { $script:mouth.Visibility = 'Visible'; $script:mouth.Width = 0.95 * $c; $script:mouth.Height = 0.95 * $c; [System.Windows.Controls.Canvas]::SetLeft($script:mouth, 8.02 * $c); [System.Windows.Controls.Canvas]::SetTop($script:mouth, 5.55 * $c) }
}

function Update-EconomyDisplays {
  $balMin  = Get-TimeBalanceMin
  $totStr  = Format-DurationZh ([double]$script:petState.totalOnlineSec)
  $ownCnt  = $script:petState.unlockedOutfits.Count
  $totOut  = $script:outfitCatalog.Count
  if ($script:wardCoinTxt)   { $script:wardCoinTxt.Text   = "⏱ 可用 $balMin 分" }
  if ($script:feedCoinTxt)   { $script:feedCoinTxt.Text   = "⏱ 可用 $balMin 分" }
  if ($script:aboutCoinTxt)  { $script:aboutCoinTxt.Text  = "⏱ $balMin 分" }
  if ($script:aboutTimeTxt)  { $script:aboutTimeTxt.Text  = "累计陪伴 $totStr · 可用时长 $balMin 分 · 已解锁服装 $ownCnt / $totOut 套" }
}

# ---- Stat Display Sync ----
function Update-StatDisplays {
  $m = [int][math]::Round($script:petState.mood)
  $h = [int][math]::Round($script:petState.hunger)
  $balMin = Get-TimeBalanceMin
  $vis = if ($script:cfg.showStats) { 'Visible' } else { 'Collapsed' }
  $script:mnuStatsWrap.Visibility    = $vis
  $script:mnuMoodTxt.Text            = "♥ $m"
  $script:mnuHungerTxt.Text          = "🍙 $h"
  $script:setStatsReadout.Visibility = $vis
  $script:setStatsTxt.Text           = "♥ $m · 🍙 $h · ⏱ ${balMin}分"
  $script:feedStatsBox.Visibility    = $vis
  $script:feedMoodVal.Text           = "$m%"
  $script:feedHungerVal.Text         = "$h%"
  $mFill = [Math]::Max(0.0, [Math]::Min(100.0, [double]$m))
  $hFill = [Math]::Max(0.0, [Math]::Min(100.0, [double]$h))
  $script:feedMoodFillCol.Width      = New-Object System.Windows.GridLength($mFill, [System.Windows.GridUnitType]::Star)
  $script:feedMoodRestCol.Width      = New-Object System.Windows.GridLength((100.0 - $mFill), [System.Windows.GridUnitType]::Star)
  $script:feedMoodBar.Visibility     = if ($mFill -gt 0) { 'Visible' } else { 'Collapsed' }
  $script:feedHungerFillCol.Width    = New-Object System.Windows.GridLength($hFill, [System.Windows.GridUnitType]::Star)
  $script:feedHungerRestCol.Width    = New-Object System.Windows.GridLength((100.0 - $hFill), [System.Windows.GridUnitType]::Star)
  $script:feedHungerBar.Visibility   = if ($hFill -gt 0) { 'Visible' } else { 'Collapsed' }
  Update-EconomyDisplays
  $pillParts = New-Object System.Collections.ArrayList
  if ($script:cfg.showStats) { [void]$pillParts.Add("♥ $m  🍙 $h") }
  if ($script:runningAgentCount -gt 0) { [void]$pillParts.Add("⚡ $($script:runningAgentCount)任务运行中") }
  if ($script:cfg.meetingDnd -and (Test-Path $script:DndFile)) { [void]$pillParts.Add('🔕 会议勿扰') }
  if ($script:reminders -and $script:reminders.Count -gt 0) {
    $soon = ($script:reminders | Sort-Object dueAt | Select-Object -First 1)
    $leftSec = [Math]::Max(0, [int](($soon.dueAt - [DateTime]::UtcNow).TotalSeconds))
    $mm = [int][math]::Floor($leftSec / 60); $ss = $leftSec % 60
    [void]$pillParts.Add(("{0} {1:D2}:{2:D2}" -f $soon.icon, $mm, $ss))
  }
  $script:hoverStatTxt.Text = ($pillParts -join ' · ')
  $showPill = (($pillParts.Count -gt 0) -and ($script:petHovered -or $script:runningAgentCount -gt 0) -and ($script:panelMode -eq 'watch') -and (-not $script:isDragging))
  $script:hoverStatPill.Visibility = if ($showPill) { 'Visible' } else { 'Collapsed' }
}

# ---- Context % & API Balance Telemetry Sync ----
function Read-TelemetryObj {
  if (-not (Test-Path $script:TelemetryFile)) { return $null }
  try {
    $raw = Read-TextShared $script:TelemetryFile
    if (-not [string]::IsNullOrWhiteSpace($raw)) { return ($raw | ConvertFrom-Json -ErrorAction Stop) }
  } catch {}
  return $null
}

function Update-TelemetryDisplays {
  $tel = $script:telemetry
  $show = [bool]$script:cfg.showTelemetry
  $vis = if ($show) { 'Visible' } else { 'Collapsed' }

  $pct = if ($tel -and $null -ne $tel.contextPct) { [double]$tel.contextPct } else { 0.0 }
  $shortTok = if ($tel -and $tel.contextShort) { [string]$tel.contextShort } else { '0/200k' }
  $balKind  = if ($tel -and $tel.balanceKind)  { [string]$tel.balanceKind }  else { 'balance' }
  $balTxt   = if ($tel -and $tel.balanceText)  { [string]$tel.balanceText }  else { '--' }
  $balDet   = if ($tel -and $tel.balanceDetail){ [string]$tel.balanceDetail } else { 'API 余额 / 会员额度（点击刷新）' }
  $prov     = if ($tel -and $tel.provider)     { [string]$tel.provider }     else { '' }
  $cost     = if ($tel -and $null -ne $tel.sessionCost) { [double]$tel.sessionCost } else { 0.0 }
  $qMinRem  = if ($tel -and $null -ne $tel.quotaMinRem) { [int]$tel.quotaMinRem } else { 100 }

  $barHex = if ($pct -ge 85.0) { '#D9534F' } elseif ($pct -ge 60.0) { '#E09B3D' } else { '#48B872' }
  $barBr  = Br $barHex
  $pctStr = if ($pct -eq [math]::Floor($pct)) { "$([int]$pct)%" } else { "$pct%" }
  $ctxLabel = "上下文 $pctStr"
  $ctxTip   = "当前上下文占用 $pctStr（$shortTok tokens）" + $(if ($pct -ge 80.0) { ' · 建议输入 /compact 压缩上下文' } else { '' })

  $balBr = $script:pal.roleClaude
  if ($balKind -eq 'quota') {
    $balLabel = $balTxt
    $balTip   = "$balDet`n点击立即刷新额度"
    $balBr    = if ($qMinRem -le 15) { Br '#D9534F' } elseif ($qMinRem -le 35) { Br '#E09B3D' } else { $script:pal.roleClaude }
    # Compact form for narrow right-click menu & settings sidebar (e.g. "⚡ 82%/65%")
    $compactQ = $balTxt
    if ($balTxt -match '5h余(\d+)%.*周余(\d+)%') { $compactQ = "⚡ $($Matches[1])%/$($Matches[2])%" }
    elseif ($balTxt -match '5h余(\d+)%')        { $compactQ = "⚡ 5h:$($Matches[1])%" }
    elseif ($balTxt -match '周余(\d+)%')        { $compactQ = "⚡ 周:$($Matches[1])%" }
    $mnuBalDisp = $compactQ
    $setBalDisp = $compactQ
  } elseif ($balKind -eq 'cost' -or $balTxt.StartsWith('本次')) {
    $balLabel   = $balTxt
    $balTip     = "$balDet · 点击刷新"
    $mnuBalDisp = $balTxt
    $setBalDisp = $balTxt
  } else {
    $balLabel   = "余额 $balTxt"
    $balTip     = "$balDet · 本次消耗 `$$cost · 点击立即刷新"
    $mnuBalDisp = "💰 $balTxt"
    $setBalDisp = "💰 $balTxt"
  }

  $wMain = [Math]::Max(2.0, [math]::Round(($pct / 100.0) * 36.0, 1))
  $wIn   = [Math]::Max(2.0, [math]::Round(($pct / 100.0) * 32.0, 1))

  $script:ctxBarFill.Width      = $wMain; $script:ctxBarFill.Background   = $barBr
  $script:inCtxBarFill.Width    = $wIn;   $script:inCtxBarFill.Background = $barBr
  $script:ctxTxt.Text           = $ctxLabel; $script:ctxTxt.ToolTip = $ctxTip
  $script:inCtxTxt.Text         = $ctxLabel; $script:inCtxTxt.ToolTip = $ctxTip
  $script:balTxt.Text           = $balLabel; $script:balTxt.Foreground   = $balBr; $script:btnBalRefresh.ToolTip   = $balTip
  $script:inBalTxt.Text         = $balLabel; $script:inBalTxt.Foreground = $balBr; $script:btnInBalRefresh.ToolTip = $balTip

  $script:mnuTelWrap.Visibility    = $vis
  $script:mnuCtxTxt.Text           = "📊 $pctStr"
  $script:mnuCtxTxt.Foreground     = $barBr
  $script:mnuBalTxt.Text           = $mnuBalDisp
  $script:mnuBalTxt.Foreground     = $balBr
  $script:mnuTelWrap.ToolTip       = "$ctxTip`n$balDet"

  $script:setTelReadout.Visibility = $vis
  $script:setTelTxt.Text           = "📊 $pctStr · $setBalDisp"
  $script:setTelReadout.ToolTip    = if ($prov) { "$prov · $ctxTip`n$balDet" } else { "$ctxTip`n$balDet" }

  Sync-CollapseChevronPlacement
}

function Request-BalanceRefresh {
  try {
    $script:balTxt.Text = '刷新中…'
    $script:inBalTxt.Text = '刷新中…'
    [IO.File]::AppendAllText($script:InboxFile, "/refresh_balance`r`n", $script:utf8NoBom)
  } catch {}
}

# ---- Smart Positioning ----
function Clamp-Pet {
  $area = [System.Windows.SystemParameters]::WorkArea
  $minX = $area.Left - $script:spriteBaseX + 6; $maxX = $area.Right - ($script:spriteBaseX + $script:spriteW) - 6
  $minY = $area.Top - $script:spriteBaseY + 12; $maxY = $area.Bottom - ($script:spriteBaseY + $script:spriteH) - 10
  if ($script:petX -lt $minX) { $script:petX = $minX }
  if ($script:petX -gt $maxX) { $script:petX = $maxX }
  if ($script:petY -lt $minY) { $script:petY = $minY }
  if ($script:petY -gt $maxY) { $script:petY = $maxY }
}
function Set-DefaultPetPos {
  $area = [System.Windows.SystemParameters]::WorkArea
  $script:petX = $area.Right - ($script:spriteBaseX + $script:spriteW) - 90
  $script:petY = $area.Bottom - ($script:spriteBaseY + $script:spriteH) - 310
  Clamp-Pet; $script:homeX = $script:petX; $script:homeY = $script:petY
}
function Update-PetPos { $script:winPet.Left = $script:petX; $script:winPet.Top = $script:petY }

function Choose-ComicPlacement([double]$bw, [double]$bh) {
  $area = [System.Windows.SystemParameters]::WorkArea
  $petLeft = $script:petX + $script:spriteBaseX; $petRight = $petLeft + $script:spriteW
  $petTop  = $script:petY + $script:spriteBaseY
  $spaceLeft = $petLeft - $area.Left; $spaceRight = $area.Right - $petRight; $spaceTop = $petTop - $area.Top
  if ($spaceTop -ge ($bh - 20)) {
    if ($spaceRight -lt 260 -or $spaceLeft -gt ($spaceRight + 100)) { return 'top-left' }
    return 'top-right'
  }
  if ($spaceLeft -ge ($bw - 24) -and $spaceLeft -ge $spaceRight) { return 'left' }
  if ($spaceRight -ge ($bw - 24)) { return 'right' }
  return 'bottom'
}

function Update-BubblePos {
  if (-not $script:winBubble.IsVisible) { return }
  $b = $script:winBubble; $b.UpdateLayout()
  $bw = $b.ActualWidth; $bh = $b.ActualHeight
  if ($bw -le 0 -or $bh -le 0) { return }

  $area = [System.Windows.SystemParameters]::WorkArea
  $petLeft = $script:petX + $script:spriteBaseX; $petRight = $petLeft + $script:spriteW
  $petCx   = $petLeft + ($script:spriteW / 2)
  $petTop  = $script:petY + $script:spriteBaseY; $petBot = $petTop + $script:spriteH
  $petCy   = $petTop + ($script:spriteH / 2)
  $isLyrics = ([string]$script:cfg.style -eq 'lyrics')

  if ($script:panelMode -eq 'watch') {
    if ($script:liveHost.Visibility -eq 'Visible') {
      $place = Choose-ComicPlacement $bw $bh
      if ($place -ne $script:currentTailSide) {
        $script:currentTailSide = $place
        Apply-PadForPlacement $script:padCurrent $place $isLyrics
        $b.UpdateLayout(); $bw = $b.ActualWidth; $bh = $b.ActualHeight
        Refresh-ComicPath $script:pathCurrent $script:padCurrent $place $isLyrics
      } else { Refresh-ComicPath $script:pathCurrent $script:padCurrent $place $isLyrics }
      switch ($place) {
        'top-left'  { $left = $petCx - $bw + 72; $top = $petTop - $bh + 6 }
        'top-right' { $left = $petCx - 72;       $top = $petTop - $bh + 6 }
        'left'      { $left = $petLeft - $bw + 24; $top = $petCy - ($bh * 0.52) }
        'right'     { $left = $petRight - 24;      $top = $petCy - ($bh * 0.52) }
        default     { $left = $petCx - ($bw / 2);  $top = $petBot - 16 }
      }
    } else {
      $left = $petCx - ($bw / 2); $top = $petTop - $bh - 10
      if ($top -lt $area.Top) { $top = $petBot + 4 }
    }
  } else {
    $spaceBot = $area.Bottom - $petBot; $spaceTop = $petTop - $area.Top
    $spaceLeft = $petLeft - $area.Left; $spaceRight = $area.Right - $petRight
    if ($spaceBot -ge ($bh - 30)) {
      $top = $petBot - 12
      if ($spaceRight -lt 220) { $left = $petRight - $bw + 32 }
      elseif ($spaceLeft -lt 220) { $left = $petLeft - 32 }
      else { $left = $petCx - ($bw / 2) }
    } elseif ($spaceLeft -ge ($bw - 28) -and $spaceLeft -ge $spaceRight) {
      $left = $petLeft - $bw + 22; $top = $area.Bottom - $bh + 14
    } elseif ($spaceRight -ge ($bw - 28)) {
      $left = $petRight - 22; $top = $area.Bottom - $bh + 14
    } elseif ($spaceTop -ge ($bh - 30)) {
      $top = $petTop - $bh + 14; $left = $petCx - ($bw / 2)
    } else {
      $left = $petCx - ($bw / 2); $top = $petBot - 12
    }
  }

  if ($left + $bw -gt $area.Right + 18)  { $left = $area.Right - $bw + 18 }
  if ($left -lt $area.Left - 18)         { $left = $area.Left - 18 }
  if ($top + $bh -gt $area.Bottom + 18)  { $top = $area.Bottom - $bh + 18 }
  if ($top -lt $area.Top - 18)           { $top = $area.Top - 18 }
  $b.Left = $left; $b.Top = $top
  Sync-AcrylicBackdrops
}

# ---- Sessions (/resume) Discovery & Transcript Loader ----
function Get-RecentSessions {
  $list = New-Object System.Collections.ArrayList
  if (-not (Test-Path $script:SessionsDir)) { return $list }
  $files = Get-ChildItem $script:SessionsDir -Filter '*.jsonl' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 14
  foreach ($f in $files) {
    $sid = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    $title = ''
    try {
      $head = Get-Content $f.FullName -TotalCount 35 -Encoding UTF8 -ErrorAction SilentlyContinue
      foreach ($ln in $head) {
        if (-not $ln) { continue }
        if ($ln -match '"aiTitle"\s*:\s*"([^"]+)"') { $title = $Matches[1]; break }
      }
      if (-not $title) {
        foreach ($ln in $head) {
          if ($ln -match '"type":"user"') {
            try {
              $obj = $ln | ConvertFrom-Json -ErrorAction Stop
              $ct = $obj.message.content
              $rawU = ''
              if ($ct -is [string] -and $ct.Length -gt 0) { $rawU = $ct }
              elseif ($ct -is [System.Array]) {
                foreach ($b in $ct) { if ($b.type -eq 'text' -and $b.text) { $rawU = $b.text; break } }
              }
              if ($rawU) {
                $cleanT = ($rawU -replace '(?s)^mode:.*?user:\s*', '' -replace '(?s)^\[TOOL:[^\]]+\]\s*', '' -replace '\s+', ' ').Trim()
                if ($cleanT.Length -gt 0 -and $cleanT -ne '(none)' -and (-not $cleanT.StartsWith('Look at the attached')) -and (-not $cleanT.StartsWith('mode:'))) {
                  $title = $cleanT; break
                }
              }
            } catch {}
          }
        }
      }
      if (-not $title) {
        foreach ($ln in $head) {
          if ($ln -match '"type":"assistant"') {
            try {
              $obj = $ln | ConvertFrom-Json -ErrorAction Stop
              foreach ($b in $obj.message.content) {
                if ($b.type -eq 'text' -and $b.text) {
                  $cleanA = ($b.text -replace '(?:\r?\n)+\s*(?:[（(])?(?:跳过|未验证|风险)[:：][\s\S]*$', '' -replace '\s+', ' ').Trim()
                  if ($cleanA.Length -gt 0 -and $cleanA -ne '[SILENT]') { $title = $cleanA; break }
                }
              }
              if ($title) { break }
            } catch {}
          }
        }
      }
    } catch {}
    if (-not $title) { $title = "对话 $($sid.Substring(0, 8))" }
    if ($title.Length -gt 28) { $title = $title.Substring(0, 27) + '…' }
    $ageMin = [int]((Get-Date) - $f.LastWriteTime).TotalMinutes
    $timeStr = if ($ageMin -lt 2) { '刚刚' } elseif ($ageMin -lt 60) { "${ageMin}分钟前" } elseif ($f.LastWriteTime.Date -eq (Get-Date).Date) { $f.LastWriteTime.ToString('HH:mm') } else { $f.LastWriteTime.ToString('MM-dd HH:mm') }
    [void]$list.Add([pscustomobject]@{ id = $sid; title = $title; time = $timeStr; path = $f.FullName })
  }
  return $list
}

function Load-SessionHistory([string]$sid) {
  $script:history.Clear()
  $path = Join-Path $script:SessionsDir "$sid.jsonl"
  if (-not (Test-Path $path)) { Render-Log $true; return }
  try {
    $lines = Get-Content $path -Tail 120 -Encoding UTF8 -ErrorAction SilentlyContinue
    foreach ($ln in $lines) {
      if (-not $ln) { continue }
      if ($ln -notmatch '"type":"(user|assistant)"') { continue }
      try { $obj = $ln | ConvertFrom-Json -ErrorAction Stop } catch { continue }
      if ($obj.type -eq 'user' -and $obj.message) {
        $txt = ''
        $ct = $obj.message.content
        if ($ct -is [string]) { $txt = $ct }
        elseif ($ct -is [System.Array]) {
          foreach ($b in $ct) { if ($b.type -eq 'text' -and $b.text) { $txt += $b.text } }
        }
        $txt = $txt.Trim()
        if ($txt -match '(?s)user:\s*(.+)$') { $txt = $Matches[1].Trim() }
        if ($txt.Length -gt 0 -and $txt -ne '(none)' -and (-not $txt.StartsWith('Look at the attached screenshot'))) {
          if ($txt.Length -gt 180) { $txt = $txt.Substring(0, 178) + '…' }
          [void]$script:history.Add([pscustomobject]@{ role = 'me'; text = $txt })
        }
      } elseif ($obj.type -eq 'assistant' -and $obj.message -and $obj.message.content) {
        $txt = ''
        foreach ($b in $obj.message.content) { if ($b.type -eq 'text' -and $b.text) { $txt += $b.text } }
        $txt = ($txt -replace '(?:\r?\n)+\s*(?:[（(])?(?:跳过|未验证|风险)[:：][\s\S]*$', '').Trim()
        if ($txt.Length -gt 0 -and $txt -ne '[SILENT]') {
          [void]$script:history.Add([pscustomobject]@{ role = 'claude'; text = $txt })
        }
      }
    }
    while ($script:history.Count -gt 60) { $script:history.RemoveAt(0) }
  } catch {}
  Render-Log $true
}

function Populate-SessionsPanel {
  $script:sessList.Children.Clear()
  $p = $script:pal
  $meta = Get-BackendMeta
  $curSid = if ($meta -and $meta.sessionId) { [string]$meta.sessionId } else { '' }
  $sessions = Get-RecentSessions
  if ($sessions.Count -eq 0) {
    $empty = New-Object System.Windows.Controls.TextBlock
    $empty.Text = '暂无历史对话记录'; $empty.Foreground = $p.placeholder; $empty.FontSize = 12.5; $empty.Margin = [System.Windows.Thickness]::new(4, 10, 4, 10)
    [void]$script:sessList.Children.Add($empty)
    return
  }
  $cardStyle = $script:winBubble.FindResource('GridCardBtn')
  foreach ($s in $sessions) {
    $isCur = ($curSid -and ($s.id -ieq $curSid))
    $btn = New-Object System.Windows.Controls.Button
    $btn.Style = $cardStyle
    $btn.Tag = $s.id
    $btn.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
    $btn.Padding = [System.Windows.Thickness]::new(11, 8, 11, 8)
    Set-GridCardStyle $btn $isCur

    $g = New-Object System.Windows.Controls.Grid
    $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::Auto
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)

    $t1 = New-Object System.Windows.Controls.TextBlock
    $prefix = if ($isCur) { '● ' } else { '' }
    $t1.Text = $prefix + $s.title
    $t1.FontSize = 12.5; $t1.FontWeight = if ($isCur) { 'SemiBold' } else { 'Normal' }
    $t1.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    $t1.TextTrimming = 'CharacterEllipsis'
    [System.Windows.Controls.Grid]::SetColumn($t1, 0)

    $t2 = New-Object System.Windows.Controls.TextBlock
    $t2.Text = $s.time; $t2.FontSize = 11; $t2.Opacity = 0.65; $t2.Margin = [System.Windows.Thickness]::new(8, 0, 0, 0); $t2.VerticalAlignment = 'Center'
    $t2.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    [System.Windows.Controls.Grid]::SetColumn($t2, 1)

    [void]$g.Children.Add($t1); [void]$g.Children.Add($t2)
    $btn.Content = $g
    $btn.Add_Click({
      param($sender, $e)
      try {
        $targetSid = [string]$sender.Tag
        try { [IO.File]::AppendAllText($script:InboxFile, "/resume $targetSid`r`n", $script:utf8NoBom) } catch {}
        Load-SessionHistory $targetSid
        Set-PanelMode 'chat'
      } catch {}
    })
    [void]$script:sessList.Children.Add($btn)
  }
}

# ---- Multi-Agent Butler Task Manager Logic ----
function Read-AgentsList {
  $arr = New-Object System.Collections.ArrayList
  if (-not (Test-Path $script:AgentsFile)) { return ,$arr }
  try {
    $raw = Read-TextShared $script:AgentsFile
    if (-not [string]::IsNullOrWhiteSpace($raw)) {
      $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
      if ($parsed -is [System.Array]) {
        foreach ($it in $parsed) { [void]$arr.Add($it) }
      } elseif ($null -ne $parsed) {
        [void]$arr.Add($parsed)
      }
    }
  } catch {}
  return ,$arr
}

function Open-AgentInTerminal($ag) {
  try {
    $sid = [string]$ag.sessionId
    if (-not $sid) { return }
    $workDir = if ($ag.workDir -and (Test-Path ([string]$ag.workDir))) { [string]$ag.workDir } else { Resolve-DefaultWorkDir }
    $agName = ([string]$ag.name -replace '["&|<>^]', '')
    $cmdLine = "title ClaudePet Agent #$($ag.id) $agName & cd /d `"$workDir`" & claude --permission-mode auto --resume $sid"
    Start-Process cmd.exe -WorkingDirectory $workDir -ArgumentList @('/k', $cmdLine)
    Trigger-PetAnim 'hop' 0.55
    Log "open agent terminal #$($ag.id) sid=$sid"
  } catch { Log "ERR open agent term: $($_.Exception.Message)" }
}

function Remove-FinishedAgent([int]$agId) {
  $mx = New-Object System.Threading.Mutex($false, 'Global\ClaudePetAgentsLock')
  $locked = $false
  try {
    $locked = $mx.WaitOne(2500)
    $list = Read-AgentsList
    $keep = @()
    foreach ($it in $list) {
      if ([int]$it.id -ne $agId) { $keep += $it }
    }
    $json = if ($keep.Count -eq 0) { '[]' } else { ConvertTo-Json -InputObject @($keep) -Depth 6 }
    [IO.File]::WriteAllText($script:AgentsFile, $json, $script:utf8NoBom)
  } catch {}
  finally {
    if ($locked) { try { $mx.ReleaseMutex() } catch {} }
    $mx.Dispose()
  }
  Populate-AgentsPanel
}

function Populate-AgentsPanel {
  if ($null -eq $script:agentsList) { return }
  $script:agentsList.Children.Clear()
  $p = $script:pal
  $agents = Read-AgentsList
  $runCnt = 0
  foreach ($a in $agents) { if ([string]$a.status -eq 'running') { $runCnt++ } }
  $script:runningAgentCount = $runCnt

  $modeTxt = if ($script:cfg.multiAgent) {
    $winTxt = if ([string]$script:cfg.backendMode -eq 'window') { '弹出终端' } else { '后台静默' }
    "多 Agent 管家已开启 · $winTxt · 运行中 $runCnt / $([int]$script:cfg.maxAgents)"
  } else {
    '多 Agent 管家当前未开启 · 可点下方设置随时启用'
  }
  $script:agentsSub.Text = $modeTxt

  if ($agents.Count -eq 0) {
    $emptyCard = New-Object System.Windows.Controls.Border
    $emptyCard.CornerRadius = New-Object System.Windows.CornerRadius(10)
    $emptyCard.Background = $p.pillBg
    $emptyCard.Padding = [System.Windows.Thickness]::new(14, 16, 14, 16)
    $emptyTb = New-Object System.Windows.Controls.TextBlock
    $emptyTb.Text = if ($script:cfg.multiAgent) { '暂无后台任务。直接跟桌宠布置复杂编码或研究任务，它会自动派发独立 Agent 后台完成并汇报。' } else { '暂无后台任务。开启「多 Agent 管家」后，复杂长任务将自动交由后台独立 Agent 并行处理。' }
    $emptyTb.Foreground = $p.labelText; $emptyTb.FontSize = 12; $emptyTb.TextWrapping = 'Wrap'
    $emptyTb.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    $emptyCard.Child = $emptyTb
    [void]$script:agentsList.Children.Add($emptyCard)
    return
  }

  $ghostStyle = $script:winBubble.FindResource('GhostIconBtn')
  $ordered = @($agents | Sort-Object @{ Expression = { if ([string]$_.status -eq 'running') { 0 } else { 1 } } }, @{ Expression = { -[int]$_.id } })
  foreach ($ag in $ordered) {
    $st = [string]$ag.status
    $dotHex = switch ($st) { 'running' { '#E09B3D' } 'done' { '#48B872' } 'failed' { '#D9534F' } default { '#8E8E93' } }
    $stLbl  = switch ($st) { 'running' { '运行中' }  'done' { '已完成' }  'failed' { '失败' }    default { '已停止' } }

    $elapsedStr = ''
    try {
      $t0 = [DateTime]::Parse([string]$ag.startedAt).ToUniversalTime()
      $endField = if ($ag.finishedAt) { [string]$ag.finishedAt } elseif ($ag.endedAt) { [string]$ag.endedAt } else { '' }
      $t1 = if ($st -eq 'running' -or (-not $endField)) { [DateTime]::UtcNow } else { [DateTime]::Parse($endField).ToUniversalTime() }
      $sec = [Math]::Max(0, [int]($t1 - $t0).TotalSeconds)
      $elapsedStr = if ($sec -ge 60) { "$([int][math]::Floor($sec/60))m$($sec%60)s" } else { "${sec}s" }
    } catch {}

    $card = New-Object System.Windows.Controls.Border
    $card.CornerRadius = New-Object System.Windows.CornerRadius(8.5)
    $card.Background = if ([bool]$script:cfg.acrylic) { $p.win11CardBgAc } else { $p.win11CardBg }
    $card.BorderBrush = $p.win11CardBd
    $card.BorderThickness = [System.Windows.Thickness]::new(1)
    $card.Padding = [System.Windows.Thickness]::new(12, 9, 10, 9)
    $card.Margin = [System.Windows.Thickness]::new(0, 0, 0, 7)

    $sp = New-Object System.Windows.Controls.StackPanel

    $topGrid = New-Object System.Windows.Controls.Grid
    $tc0 = New-Object System.Windows.Controls.ColumnDefinition; $tc0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $tc1 = New-Object System.Windows.Controls.ColumnDefinition; $tc1.Width = [System.Windows.GridLength]::Auto
    [void]$topGrid.ColumnDefinitions.Add($tc0); [void]$topGrid.ColumnDefinitions.Add($tc1)

    $titleSp = New-Object System.Windows.Controls.StackPanel; $titleSp.Orientation = 'Horizontal'; $titleSp.VerticalAlignment = 'Center'
    $dot = New-Object System.Windows.Shapes.Ellipse; $dot.Width = 7; $dot.Height = 7; $dot.Fill = Br $dotHex; $dot.Margin = [System.Windows.Thickness]::new(0, 0, 7, 0); $dot.VerticalAlignment = 'Center'
    $nmTb = New-Object System.Windows.Controls.TextBlock
    $nmTb.Text = "#$($ag.id) $($ag.name)"
    $nmTb.FontSize = 12.5; $nmTb.FontWeight = 'SemiBold'; $nmTb.Foreground = $p.textDefault
    $nmTb.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    $nmTb.TextTrimming = 'CharacterEllipsis'; $nmTb.MaxWidth = 195; $nmTb.VerticalAlignment = 'Center'
    $metaTb = New-Object System.Windows.Controls.TextBlock
    $metaTb.Text = " · $stLbl" + $(if ($elapsedStr) { " ($elapsedStr)" } else { '' })
    $metaTb.FontSize = 11; $metaTb.Foreground = $p.labelText; $metaTb.VerticalAlignment = 'Center'
    $metaTb.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    [void]$titleSp.Children.Add($dot); [void]$titleSp.Children.Add($nmTb); [void]$titleSp.Children.Add($metaTb)
    [System.Windows.Controls.Grid]::SetColumn($titleSp, 0)

    $actSp = New-Object System.Windows.Controls.StackPanel; $actSp.Orientation = 'Horizontal'; $actSp.VerticalAlignment = 'Center'
    $bTerm = New-Object System.Windows.Controls.Button
    $bTerm.Style = $ghostStyle; $bTerm.Width = 24; $bTerm.Height = 22; $bTerm.Margin = [System.Windows.Thickness]::new(4, 0, 2, 0)
    $bTerm.ToolTip = '在终端中查看或接管此 Agent 会话'
    $bTermTxt = New-Object System.Windows.Controls.TextBlock; $bTermTxt.Text = '>_'; $bTermTxt.FontSize = 10.5; $bTermTxt.FontWeight = 'Bold'; $bTermTxt.Foreground = $p.labelText
    $bTerm.Content = $bTermTxt
    $agCopy = $ag
    $bTerm.Add_Click({ Open-AgentInTerminal $agCopy }.GetNewClosure())

    $bAct = New-Object System.Windows.Controls.Button
    $bAct.Style = $ghostStyle; $bAct.Width = 22; $bAct.Height = 22
    $bAct.ToolTip = if ($st -eq 'running') { '中止此后台任务' } else { '移除此条记录' }
    $bActTxt = New-Object System.Windows.Controls.TextBlock; $bActTxt.Text = '✕'; $bActTxt.FontSize = 10.5; $bActTxt.Foreground = if ($st -eq 'running') { $p.dangerFg } else { $p.labelText }
    $bAct.Content = $bActTxt
    $agIdCopy = [int]$ag.id; $isRunCopy = ($st -eq 'running')
    $bAct.Add_Click({
      try {
        if ($isRunCopy) {
          [IO.File]::AppendAllText($script:InboxFile, "/agent stop $agIdCopy`r`n", $script:utf8NoBom)
        } else {
          Remove-FinishedAgent $agIdCopy
        }
      } catch {}
    }.GetNewClosure())

    [void]$actSp.Children.Add($bTerm); [void]$actSp.Children.Add($bAct)
    [System.Windows.Controls.Grid]::SetColumn($actSp, 1)
    [void]$topGrid.Children.Add($titleSp); [void]$topGrid.Children.Add($actSp)

    $detailTxt = if ($st -eq 'running') { [string]$ag.step } else { [string]$ag.summary }
    if (-not $detailTxt) { $detailTxt = [string]$ag.step }
    if ($detailTxt.Length -gt 88) { $detailTxt = $detailTxt.Substring(0, 86) + '…' }
    $detTb = New-Object System.Windows.Controls.TextBlock
    $detTb.Text = $detailTxt; $detTb.FontSize = 11.5; $detTb.Foreground = $p.labelText
    $detTb.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    $detTb.TextWrapping = 'Wrap'; $detTb.Margin = [System.Windows.Thickness]::new(14, 4, 2, 0)

    [void]$sp.Children.Add($topGrid); [void]$sp.Children.Add($detTb)
    $card.Child = $sp
    [void]$script:agentsList.Children.Add($card)
  }
}

# ---- Paginated Wardrobe (12 Multi-Part Outfits + Try-On & Unlock Economy) ----
function Render-WardrobePage([int]$page, [int]$slideDir = 0) {
  if ($null -eq $script:wardGrid) { return }
  $script:wardPage = [Math]::Max(0, [Math]::Min(1, $page))
  $script:wardGrid.Children.Clear()
  $p = $script:pal
  $cardStyle = $script:winBubble.FindResource('GridCardBtn')
  $balMin = Get-TimeBalanceMin
  $items = @($script:outfitCatalog | Where-Object { $_.page -eq $script:wardPage })
  $curEquipped = [string]$script:cfg.outfit
  $previewId   = if ($script:tryOnOutfit) { $script:tryOnOutfit } else { $curEquipped }

  $idx = 0
  foreach ($it in $items) {
    $isOwned    = Test-OutfitUnlocked $it.id
    $isEquipped = ($it.id -eq $curEquipped)
    $isTryOn    = ($script:tryOnOutfit -eq $it.id -and (-not $isOwned))

    $btn = New-Object System.Windows.Controls.Button
    $btn.Style = $cardStyle
    $mRight = if (($idx % 2) -eq 0) { 8 } else { 0 }
    $mBot   = if ($idx -lt 4) { 8 } else { 0 }
    $btn.Margin  = [System.Windows.Thickness]::new(0, 0, $mRight, $mBot)
    $btn.Padding = [System.Windows.Thickness]::new(10, 8, 9, 8)
    Set-GridCardStyle $btn ($isEquipped -or $isTryOn)

    $outer = New-Object System.Windows.Controls.Grid
    $sp = New-Object System.Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    $em = New-Object System.Windows.Controls.TextBlock
    $em.Text = $it.emoji; $em.FontSize = 18; $em.VerticalAlignment = 'Center'; $em.Margin = [System.Windows.Thickness]::new(0, 0, 8, 0)
    $txtSp = New-Object System.Windows.Controls.StackPanel; $txtSp.VerticalAlignment = 'Center'

    $topRow = New-Object System.Windows.Controls.StackPanel; $topRow.Orientation = 'Horizontal'
    $nm = New-Object System.Windows.Controls.TextBlock
    $nm.Text = $it.name; $nm.FontSize = 12.5; $nm.FontWeight = 'SemiBold'
    $nm.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Variable Text, Microsoft YaHei UI'
    $badge = New-Object System.Windows.Controls.TextBlock
    $badge.FontSize = 10; $badge.FontWeight = 'SemiBold'; $badge.Margin = [System.Windows.Thickness]::new(5, 1.5, 0, 0); $badge.VerticalAlignment = 'Center'
    $badge.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Variable Text, Microsoft YaHei UI'
    if ($isEquipped -and (-not $script:tryOnOutfit)) {
      $badge.Text = '穿戴中'; $badge.Foreground = $p.roleClaude
    } elseif ($isTryOn) {
      $badge.Text = '试穿中'; $badge.Foreground = Br '#E09B3D'
    } elseif ($isOwned) {
      $badge.Text = '已拥有'; $badge.Foreground = Br '#48B872'
    } else {
      $badge.Text = "🔒 $($it.cost)分"; $badge.Foreground = if ($balMin -ge $it.cost) { $p.roleClaude } else { $p.labelText }
    }
    [void]$topRow.Children.Add($nm); [void]$topRow.Children.Add($badge)

    $ds = New-Object System.Windows.Controls.TextBlock
    $ds.Text = $it.desc; $ds.FontSize = 10.5; $ds.Opacity = 0.72; $ds.Margin = [System.Windows.Thickness]::new(0, 1.5, 0, 0)
    $ds.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Variable Text, Microsoft YaHei UI'
    [void]$txtSp.Children.Add($topRow); [void]$txtSp.Children.Add($ds)
    [void]$sp.Children.Add($em); [void]$sp.Children.Add($txtSp)
    [void]$outer.Children.Add($sp)
    $btn.Content = $outer

    $itCopy = $it
    $btn.Add_Click({ Try-OutfitItem $itCopy }.GetNewClosure())
    [void]$script:wardGrid.Children.Add($btn)
    $idx++
  }

  $script:wardPageTxt.Text = "$($script:wardPage + 1) / 2"
  Set-PillStyle $script:btnWardPrev $false
  Set-PillStyle $script:btnWardNext $false
  $script:btnWardPrev.Opacity = if ($script:wardPage -gt 0) { 1.0 } else { 0.45 }
  $script:btnWardNext.Opacity = if ($script:wardPage -lt 1) { 1.0 } else { 0.45 }

  if ($script:tryOnOutfit -and (-not (Test-OutfitUnlocked $script:tryOnOutfit))) {
    $selItem = $script:outfitCatalog | Where-Object { $_.id -eq $script:tryOnOutfit } | Select-Object -First 1
    $need = if ($selItem) { [int]$selItem.cost } else { 0 }
    $script:btnWardUnlock.Visibility = 'Visible'
    $script:btnWardUnlock.Content    = "🔓 兑换解锁 (${need}分)"
    Set-PillStyle $script:btnWardUnlock $true
    $script:btnWardClose.Content     = '取消试穿'
    Set-PillStyle $script:btnWardClose $false
    if ($balMin -ge $need) {
      $script:wardSub.Text       = "正在试穿「$($selItem.name)」（未解锁）· 点右下角消耗 ${need} 分永久解锁"
      $script:wardSub.Foreground = $p.roleClaude
    } else {
      $lack = $need - $balMin
      $script:wardSub.Text       = "正在试穿「$($selItem.name)」· 需 ${need} 分解锁（当前 ${balMin} 分，还差 ${lack} 分）"
      $script:wardSub.Foreground = $p.dangerFg
    }
  } else {
    $script:btnWardUnlock.Visibility = 'Collapsed'
    $script:btnWardClose.Content     = '完成换装'
    Set-PillStyle $script:btnWardClose $true
    $script:wardSub.Text       = '点击任意款式实时试穿，未解锁服装需累计在线时长兑换后方可保存'
    $script:wardSub.Foreground = $p.labelText
  }
  Update-EconomyDisplays

  if ($slideDir -ne 0) {
    Start-EaseAnim $script:wardGrid     ([System.Windows.UIElement]::OpacityProperty) 0.15 1 200 'SwiftOut'
    Start-EaseAnim $script:wardPageMove ([System.Windows.Media.TranslateTransform]::XProperty) (18.0 * $slideDir) 0 220 'SwiftOut'
  }
}

function Spawn-OutfitBurst([string]$outfitId) {
  switch ($outfitId) {
    'royal'  { Spawn-Particle '👑' '#FFD966' ($script:spriteBaseX + 52) 32 0 -42 17 1.3; Spawn-Particle '✨' '#FF9EC4' ($script:spriteBaseX + 20) 44 -18 -34 15 1.2; Spawn-Particle '✦' '#FFD966' ($script:spriteBaseX + 84) 44 18 -34 15 1.2 }
    'wizard' { Spawn-Particle '🔮' '#7FE3FF' ($script:spriteBaseX + 52) 32 0 -42 17 1.35; Spawn-Particle '✧' '#FFE270' ($script:spriteBaseX + 18) 46 -20 -34 16 1.3; Spawn-Particle '★' '#A78BFA' ($script:spriteBaseX + 86) 46 20 -34 16 1.3 }
    'astro'  { Spawn-Particle '🪐' '#F5C443' ($script:spriteBaseX + 52) 30 0 -42 17 1.4; Spawn-Particle '★' '#6CE8FF' ($script:spriteBaseX + 18) 44 -20 -36 15 1.3; Spawn-Particle '✨' '#FFFFFF' ($script:spriteBaseX + 86) 44 20 -36 15 1.3 }
    'ninja'  { Spawn-Particle '💨' '#DCE3EE' ($script:spriteBaseX + 20) 56 -22 -24 16 1.1; Spawn-Particle '⚔' '#FF4D5A' ($script:spriteBaseX + 52) 34 0 -44 16 1.25; Spawn-Particle '💨' '#DCE3EE' ($script:spriteBaseX + 84) 56 22 -24 16 1.1 }
    'pirate' { Spawn-Particle '🪙' '#FFD04D' ($script:spriteBaseX + 24) 36 -18 -40 16 1.35; Spawn-Particle '🪙' '#F5C443' ($script:spriteBaseX + 52) 28 0 -46 17 1.4; Spawn-Particle '⚓' '#FFD04D' ($script:spriteBaseX + 82) 36 18 -40 16 1.35 }
    'mecha'  { Spawn-Particle '⚡' '#42F5FF' ($script:spriteBaseX + 18) 40 -22 -42 17 1.35; Spawn-Particle '✦' '#FF5CA8' ($script:spriteBaseX + 52) 28 0 -48 18 1.45; Spawn-Particle '⚡' '#FFD04D' ($script:spriteBaseX + 86) 40 22 -42 17 1.35; Spawn-Particle '🔥' '#42F5FF' ($script:spriteBaseX + 52) 78 0 -18 15 1.1 }
    default  { Spawn-Particle '✨' '#FFD966' ($script:spriteBaseX + 26) 44 -14 -32 14 1.1; Spawn-Particle '★' '#FF9EC4' ($script:spriteBaseX + 78) 44 14 -32 14 1.1 }
  }
}

function Try-OutfitItem($item) {
  if ($null -eq $item) { return }
  $owned = Test-OutfitUnlocked $item.id
  Render-Outfit $item.id
  $dur = if ([int]$item.cost -ge 160) { 1.75 } else { 1.35 }
  Trigger-PetAnim ([string]$item.anim) $dur
  Spawn-OutfitBurst $item.id

  if ($owned) {
    $script:tryOnOutfit = ''
    $script:cfg.outfit  = $item.id
    Save-Cfg
    Add-PetStats 4 0
  } else {
    $script:tryOnOutfit = $item.id
  }
  Render-WardrobePage $script:wardPage 0
}

function Unlock-TryOnOutfit {
  if (-not $script:tryOnOutfit) { return }
  $item = $script:outfitCatalog | Where-Object { $_.id -eq $script:tryOnOutfit } | Select-Object -First 1
  if ($null -eq $item) { return }
  if (-not (Spend-TimeMinutes ([int]$item.cost))) {
    $lack = [int]$item.cost - (Get-TimeBalanceMin)
    $script:wardSub.Text       = "⏱ 时长不足！解锁「$($item.name)」还差 ${lack} 分钟（每在线 1 分钟 +1 分）"
    $script:wardSub.Foreground = $script:pal.dangerFg
    Trigger-PetAnim 'look_around' 0.9
    return
  }
  if (-not $script:petState.unlockedOutfits.Contains($item.id)) {
    [void]$script:petState.unlockedOutfits.Add($item.id)
  }
  $script:tryOnOutfit = ''
  $script:cfg.outfit  = $item.id
  Save-Cfg; Save-PetState
  Render-Outfit $item.id
  Add-PetStats 10 0
  $dur = if ([int]$item.cost -ge 160) { 1.95 } else { 1.55 }
  Trigger-PetAnim ([string]$item.anim) $dur
  Spawn-OutfitBurst $item.id
  Spawn-Particle '🔓' '#FFD966' ($script:spriteBaseX + 52) 38 0 -38 16 1.3
  Spawn-Particle "-$($item.cost)分" '#E09B3D' ($script:spriteBaseX + 22) 48 -14 -30 11.5 1.35
  Render-WardrobePage $script:wardPage 0
  Log "unlocked outfit=$($item.id) cost=$($item.cost)m"
}

# ---- Paginated Feed Panel (12 Foods + Time-Currency Cost & Custom FX) ----
function Render-FeedPage([int]$page, [int]$slideDir = 0) {
  if ($null -eq $script:feedGrid) { return }
  $script:feedPage = [Math]::Max(0, [Math]::Min(1, $page))
  $script:feedGrid.Children.Clear()
  $p = $script:pal
  $cardStyle = $script:winBubble.FindResource('GridCardBtn')
  $balMin = Get-TimeBalanceMin
  $items = @($script:foodCatalog | Where-Object { $_.page -eq $script:feedPage })

  $idx = 0
  foreach ($fd in $items) {
    $canAfford = ($balMin -ge [int]$fd.cost)
    $btn = New-Object System.Windows.Controls.Button
    $btn.Style = $cardStyle
    $mRight = if (($idx % 2) -eq 0) { 8 } else { 0 }
    $mBot   = if ($idx -lt 4) { 8 } else { 0 }
    $btn.Margin  = [System.Windows.Thickness]::new(0, 0, $mRight, $mBot)
    $btn.Padding = [System.Windows.Thickness]::new(10, 8, 9, 8)
    Set-GridCardStyle $btn $false

    $sp = New-Object System.Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    $em = New-Object System.Windows.Controls.TextBlock
    $em.Text = $fd.emoji; $em.FontSize = 18; $em.VerticalAlignment = 'Center'; $em.Margin = [System.Windows.Thickness]::new(0, 0, 8, 0)
    $txtSp = New-Object System.Windows.Controls.StackPanel; $txtSp.VerticalAlignment = 'Center'

    $topRow = New-Object System.Windows.Controls.StackPanel; $topRow.Orientation = 'Horizontal'
    $nm = New-Object System.Windows.Controls.TextBlock
    $nm.Text = $fd.name; $nm.FontSize = 12.5; $nm.FontWeight = 'SemiBold'
    $nm.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Variable Text, Microsoft YaHei UI'
    $costTb = New-Object System.Windows.Controls.TextBlock
    $costTb.Text = "⏱$($fd.cost)分"; $costTb.FontSize = 10; $costTb.FontWeight = 'SemiBold'
    $costTb.Margin = [System.Windows.Thickness]::new(5, 1.5, 0, 0); $costTb.VerticalAlignment = 'Center'
    $costTb.Foreground = if ($canAfford) { $p.roleClaude } else { $p.dangerFg }
    $costTb.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Variable Text, Microsoft YaHei UI'
    [void]$topRow.Children.Add($nm); [void]$topRow.Children.Add($costTb)

    $sub = New-Object System.Windows.Controls.TextBlock
    $sub.Text = "+$($fd.hunger)饱 +$($fd.mood)心 · $($fd.fx)"
    $sub.FontSize = 10; $sub.Opacity = 0.72; $sub.Margin = [System.Windows.Thickness]::new(0, 1.5, 0, 0)
    $sub.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Segoe UI Variable Text, Microsoft YaHei UI'
    [void]$txtSp.Children.Add($topRow); [void]$txtSp.Children.Add($sub)
    [void]$sp.Children.Add($em); [void]$sp.Children.Add($txtSp)
    $btn.Content = $sp

    $fdCopy = $fd
    $btn.Add_Click({ Feed-PetWithItem $fdCopy }.GetNewClosure())
    [void]$script:feedGrid.Children.Add($btn)
    $idx++
  }

  $script:feedPageTxt.Text = "$($script:feedPage + 1) / 2"
  Set-PillStyle $script:btnFeedPrev $false
  Set-PillStyle $script:btnFeedNext $false
  $script:btnFeedPrev.Opacity = if ($script:feedPage -gt 0) { 1.0 } else { 0.45 }
  $script:btnFeedNext.Opacity = if ($script:feedPage -lt 1) { 1.0 } else { 0.45 }
  $script:feedHint.Text = if ($script:feedPage -eq 0) { '第 1 页 · 经典日常零食（在线累计时长兑换，每分钟 +1 分）' } else { '第 2 页 · 奇趣特供料理（食用后触发专属表情、动作与特效！）' }
  $script:feedHint.Foreground = $p.labelText
  Update-EconomyDisplays

  if ($slideDir -ne 0) {
    Start-EaseAnim $script:feedGrid     ([System.Windows.UIElement]::OpacityProperty) 0.15 1 200 'SwiftOut'
    Start-EaseAnim $script:feedPageMove ([System.Windows.Media.TranslateTransform]::XProperty) (18.0 * $slideDir) 0 220 'SwiftOut'
  }
}

function Feed-PetWithItem($food) {
  if ($null -eq $food) { return }
  $cost = [int]$food.cost
  if (-not (Spend-TimeMinutes $cost)) {
    $lack = $cost - (Get-TimeBalanceMin)
    $script:feedHint.Text       = "⏱ 可用时长不足！兑换「$($food.name)」需 ${cost} 分，还差 ${lack} 分（在线 1 分钟 +1 分）"
    $script:feedHint.Foreground = $script:pal.dangerFg
    Trigger-PetAnim 'look_around' 0.85
    return
  }
  Set-PanelMode 'watch'
  $script:lastActivity = [DateTime]::UtcNow
  $script:propFood.Text = [string]$food.emoji; $script:propFood.Visibility = 'Visible'
  $script:propFoodScale.ScaleX = 1; $script:propFoodScale.ScaleY = 1
  Add-PetStats ([double]$food.mood) ([double]$food.hunger)

  $animName = [string]$food.anim
  $dur = switch ($animName) { 'eat_feast' { 2.3 } 'eat_spicy' { 2.15 } 'eat_coffee' { 2.0 } 'eat_bounce' { 2.1 } default { 1.9 } }
  Trigger-PetAnim $animName $dur

  Spawn-Particle "-${cost}分" '#8A7968' ($script:spriteBaseX + 46) 36 0 -30 11 1.25
  if ($script:cfg.showStats) {
    Spawn-Particle "+$([int]$food.hunger)饱食" '#E09B3D' ($script:spriteBaseX + 12) 50 -10 -26 11.5 1.35
    Spawn-Particle "+$([int]$food.mood)心情"   '#FF7A9C' ($script:spriteBaseX + 66) 44 10  -30 11.5 1.35
  }
  switch ($animName) {
    'eat_sweet'  { Spawn-Particle '♥' '#FF6B9C' ($script:spriteBaseX + 34) 44 -14 -34 15 1.3; Spawn-Particle '✨' '#FFD966' ($script:spriteBaseX + 74) 46 14 -32 14 1.2 }
    'eat_drink'  { Spawn-Particle '♪' '#7FE3FF' ($script:spriteBaseX + 28) 46 -12 -32 15 1.3; Spawn-Particle '♫' '#FFB088' ($script:spriteBaseX + 76) 42 12 -36 15 1.3 }
    'eat_spicy'  { Spawn-Particle '🔥' '#FF5733' ($script:spriteBaseX + 46) 42 0 -42 17 1.3; Spawn-Particle '💦' '#58C4F6' ($script:spriteBaseX + 22) 48 -18 -26 14 1.2; Spawn-Particle '🔥' '#FF9A3C' ($script:spriteBaseX + 78) 44 16 -38 16 1.3 }
    'eat_coffee' { Spawn-Particle '⚡' '#FFE066' ($script:spriteBaseX + 26) 44 -16 -38 16 1.25; Spawn-Particle '⚡' '#58C4F6' ($script:spriteBaseX + 76) 44 16 -38 16 1.25; Spawn-Particle '✦' '#FFFFFF' ($script:spriteBaseX + 52) 34 0 -44 14 1.1 }
    'eat_cold'   { Spawn-Particle '❄' '#7FE3FF' ($script:spriteBaseX + 28) 44 -14 -30 15 1.4; Spawn-Particle '❄' '#B8EEFF' ($script:spriteBaseX + 74) 40 14 -34 16 1.4 }
    'eat_warm'   { Spawn-Particle '♨' '#FF9E6D' ($script:spriteBaseX + 42) 40 -6 -28 16 1.5; Spawn-Particle '♥' '#FF7A9C' ($script:spriteBaseX + 68) 46 10 -32 14 1.4 }
    'eat_bounce' { Spawn-Particle '★' '#FFD966' ($script:spriteBaseX + 24) 46 -18 -38 15 1.3; Spawn-Particle '💫' '#FF9EC4' ($script:spriteBaseX + 54) 36 0 -44 16 1.3; Spawn-Particle '✦' '#68C88A' ($script:spriteBaseX + 82) 46 18 -38 15 1.3 }
    'eat_feast'  { Spawn-Particle '👑' '#FFD966' ($script:spriteBaseX + 50) 32 0 -44 18 1.5; Spawn-Particle '🎉' '#FF7A9C' ($script:spriteBaseX + 20) 44 -20 -38 16 1.4; Spawn-Particle '✨' '#58C4F6' ($script:spriteBaseX + 82) 44 20 -38 16 1.4 }
  }
  Log "feed: $($food.name) cost=${cost}m anim=$animName"
}

# ---- GitHub Releases Update Checker ----
function Compare-SemVer([string]$a, [string]$b) {
  try {
    $va = [Version](($a -replace '^v', '') -replace '-.*$', '')
    $vb = [Version](($b -replace '^v', '') -replace '-.*$', '')
    return $va.CompareTo($vb)
  } catch { return 0 }
}

function Check-GitHubUpdate {
  if ($null -eq $script:aboutUpdateStatus) { return }
  $script:aboutUpdateStatus.Text = '正在连接 GitHub Releases 检查最新版本…'
  $script:btnCheckUpdate.IsEnabled = $false
  $script:btnDownloadUpdate.Visibility = 'Collapsed'
  try {
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $hdrs = @{ 'User-Agent' = "ClaudePet/$($script:AppVersion)"; 'Accept' = 'application/vnd.github+json' }
    $rel = Invoke-RestMethod -Uri $script:ReleaseApi -Headers $hdrs -TimeoutSec 5 -ErrorAction Stop
    $tag = [string]$rel.tag_name
    $url = if ($rel.html_url) { [string]$rel.html_url } else { "$($script:RepoUrl)/releases" }
    $script:latestReleaseUrl = $url
    if ($tag -and ((Compare-SemVer $tag $script:AppVersion) -gt 0)) {
      $script:aboutUpdateStatus.Text = "✨ 发现新版本 $tag（当前 $($script:AppVersion)）· 点击右侧前往 Release 下载"
      $script:btnDownloadUpdate.Visibility = 'Visible'
      Set-PillStyle $script:btnDownloadUpdate $true
    } else {
      $script:aboutUpdateStatus.Text = "✓ 当前已是最新版本 $($script:AppVersion)（GitHub 最新：$tag）"
    }
  } catch {
    $msg = $_.Exception.Message
    if ($msg -match '404') {
      $script:latestReleaseUrl = "$($script:RepoUrl)/releases"
      $script:aboutUpdateStatus.Text = "当前版本 $($script:AppVersion) · 仓库暂未发布正式 Release 包"
      $script:btnDownloadUpdate.Content = '查看 Releases ↗'
      $script:btnDownloadUpdate.Visibility = 'Visible'
      Set-PillStyle $script:btnDownloadUpdate $false
    } else {
      $script:aboutUpdateStatus.Text = "连接 GitHub 失败，请稍后重试或点击左下角前往发布页"
    }
  } finally {
    $script:btnCheckUpdate.IsEnabled = $true
  }
}

# ---- Quick Tools Panel Logic ----
function Refresh-ToolSourcePreview {
  $clip = ''
  try { if ([System.Windows.Clipboard]::ContainsText()) { $clip = ([System.Windows.Clipboard]::GetText() -replace '\s+', ' ').Trim() } } catch {}
  $script:cachedClipText = $clip
  if ($clip.Length -gt 0 -and $script:toolSourceMode -eq 'clip') {
    $snip = if ($clip.Length -gt 44) { $clip.Substring(0, 43) + '…' } else { $clip }
    $script:toolSourceTxt.Text = "剪贴板：$snip"
  } elseif ($script:toolSourceMode -eq 'clip') {
    $script:toolSourceTxt.Text = '剪贴板为空，将自动分析当前屏幕内容'
  } else {
    $script:toolSourceTxt.Text = '模式：直接分析当前屏幕内容'
  }
  Set-PillStyle $script:btnSrcClip   ($script:toolSourceMode -eq 'clip')
  Set-PillStyle $script:btnSrcScreen ($script:toolSourceMode -eq 'screen')
}

function Run-QuickTool([string]$toolName, [string]$instruction) {
  $useClip = ($script:toolSourceMode -eq 'clip' -and $script:cachedClipText.Length -gt 0)
  $payload = if ($useClip) {
    $clipTrim = if ($script:cachedClipText.Length -gt 1200) { $script:cachedClipText.Substring(0, 1200) } else { $script:cachedClipText }
    "[TOOL:CLIP] $instruction`n内容：$clipTrim"
  } else {
    "[TOOL:SCREEN] $instruction（请直接根据我当前屏幕上的主要内容处理）"
  }
  $clipPreview = if ($script:cachedClipText.Length -gt 32) { $script:cachedClipText.Substring(0, 31) + '…' } else { $script:cachedClipText }
  $displayMe = if ($useClip) { "[$toolName] $clipPreview" } else { "[$toolName] 当前屏幕内容" }

  try { [IO.File]::AppendAllText($script:InboxFile, ($payload -replace "`r?`n", ' ') + "`r`n", $script:utf8NoBom) } catch {}
  $script:lastActivity = [DateTime]::UtcNow
  Add-History 'me' $displayMe
  $script:statusText = "💭 正在$toolName…"
  Set-PanelMode 'chat'
  Update-InlineThinking
  Trigger-PetAnim 'thinking' 25.0
  Log "tool: $toolName clip=$useClip"
}

# ---- Theme, Tabs & Inline Thinking Inside LogPanel ----
function Resolve-TextBrush {
  $tc = [string]$script:cfg.textColor
  if ([string]::IsNullOrEmpty($tc) -or $tc -eq 'auto') { return $script:pal.textDefault }
  try { return (Br $tc) } catch { return $script:pal.textDefault }
}
function Is-BrightBrush($brush) {
  try { $c = $brush.Color; return ((0.299 * $c.R + 0.587 * $c.G + 0.114 * $c.B) -gt 140) }
  catch { return (-not $script:isLightNow) }
}
function Set-PillStyle($btn, [bool]$active) {
  $p = $script:pal
  if ($active) { $btn.Background = $p.pillActBg; $btn.Foreground = $p.pillActFg }
  else { $btn.Background = $p.pillBg; $btn.Foreground = $p.pillFg }
}
function Set-GridCardStyle($btn, [bool]$active) {
  $p = $script:pal
  $useAc = [bool]$script:cfg.acrylic
  if ($active) {
    $btn.Background  = $p.pillActBg
    $btn.Foreground  = $p.pillActFg
    $btn.BorderBrush = Br '#70D77757'
  } else {
    $btn.Background  = if ($useAc) { $p.win11CardBgAc } else { $p.win11CardBg }
    $btn.Foreground  = $p.textDefault
    $btn.BorderBrush = $p.win11CardBd
  }
}
function Set-TabStyle($btn, [bool]$active) {
  $p = $script:pal
  if ($active) {
    $btn.Background = $p.win11NavActBg
    $btn.Foreground = $p.win11NavActFg
    $btn.FontWeight = 'SemiBold'
  } else {
    $btn.Background = [System.Windows.Media.Brushes]::Transparent
    $btn.Foreground = $p.labelText
    $btn.FontWeight = 'Normal'
  }
}

function Switch-SettingsTab([string]$tab, [bool]$animate = $true) {
  $order = @{ 'look' = 0; 'chat' = 1; 'voice' = 2; 'agent' = 3; 'pet' = 4; 'about' = 5 }
  if (-not $order.ContainsKey($tab)) { $tab = 'look' }
  $prevOrd = if ($order.ContainsKey($script:activeSetTab)) { $order[$script:activeSetTab] } else { 0 }
  $dir = if ($order[$tab] -ge $prevOrd) { 1.0 } else { -1.0 }
  $script:activeSetTab = $tab

  $script:pageLook.Visibility  = if ($tab -eq 'look')  { 'Visible' } else { 'Collapsed' }
  $script:pageChat.Visibility  = if ($tab -eq 'chat')  { 'Visible' } else { 'Collapsed' }
  $script:pageVoice.Visibility = if ($tab -eq 'voice') { 'Visible' } else { 'Collapsed' }
  $script:pageAgent.Visibility = if ($tab -eq 'agent') { 'Visible' } else { 'Collapsed' }
  $script:pagePet.Visibility   = if ($tab -eq 'pet')   { 'Visible' } else { 'Collapsed' }
  $script:pageAbout.Visibility = if ($tab -eq 'about') { 'Visible' } else { 'Collapsed' }

  $script:navIndLook.Visibility  = if ($tab -eq 'look')  { 'Visible' } else { 'Collapsed' }
  $script:navIndChat.Visibility  = if ($tab -eq 'chat')  { 'Visible' } else { 'Collapsed' }
  $script:navIndVoice.Visibility = if ($tab -eq 'voice') { 'Visible' } else { 'Collapsed' }
  $script:navIndAgent.Visibility = if ($tab -eq 'agent') { 'Visible' } else { 'Collapsed' }
  $script:navIndPet.Visibility   = if ($tab -eq 'pet')   { 'Visible' } else { 'Collapsed' }
  $script:navIndAbout.Visibility = if ($tab -eq 'about') { 'Visible' } else { 'Collapsed' }

  Set-TabStyle $script:tabLook  ($tab -eq 'look')
  Set-TabStyle $script:tabChat  ($tab -eq 'chat')
  Set-TabStyle $script:tabVoice ($tab -eq 'voice')
  Set-TabStyle $script:tabAgent ($tab -eq 'agent')
  Set-TabStyle $script:tabPet   ($tab -eq 'pet')
  Set-TabStyle $script:tabAbout ($tab -eq 'about')

  $script:setPageHeading.Text = switch ($tab) {
    'chat'  { '陪伴与对话' }
    'voice' { '语音与听音' }
    'agent' { '多 Agent 管家' }
    'pet'   { '桌宠与系统' }
    'about' { '关于与更新' }
    default { '外观与样式' }
  }
  if ($tab -eq 'about') { Update-EconomyDisplays }
  try { $script:setScroll.ScrollToTop() } catch {}

  if ($animate) {
    $pageEl = switch ($tab) { 'look' { $script:pageLook } 'chat' { $script:pageChat } 'voice' { $script:pageVoice } 'agent' { $script:pageAgent } 'about' { $script:pageAbout } default { $script:pagePet } }
    $mvEl   = switch ($tab) { 'look' { $script:pageLookMove } 'chat' { $script:pageChatMove } 'voice' { $script:pageVoiceMove } 'agent' { $script:pageAgentMove } 'about' { $script:pageAboutMove } default { $script:pagePetMove } }
    $indSc  = switch ($tab) { 'look' { $script:navIndLookSc } 'chat' { $script:navIndChatSc } 'voice' { $script:navIndVoiceSc } 'agent' { $script:navIndAgentSc } 'about' { $script:navIndAboutSc } default { $script:navIndPetSc } }
    Start-EaseAnim $pageEl ([System.Windows.UIElement]::OpacityProperty) 0.12 1 200 'SwiftOut'
    Start-EaseAnim $mvEl   ([System.Windows.Media.TranslateTransform]::YProperty) (14.0 * $dir) 0 230 'SwiftOut'
    Start-EaseAnim $indSc  ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 0.25 1 220 'Spring'
  }
}

function Show-SettingsWindow([string]$tab = '') {
  Hide-ContextMenu
  if ($script:isHidden) { return }
  if ($tab) { Switch-SettingsTab $tab $false }
  Update-StatDisplays
  if (-not $script:setWinPosInit) {
    $area = [System.Windows.SystemParameters]::WorkArea
    $script:winSettings.Left = $area.Left + ($area.Width  - $script:winSettings.Width)  * 0.5
    $script:winSettings.Top  = $area.Top  + ($area.Height - $script:winSettings.Height) * 0.46
    $script:setWinPosInit = $true
  }
  $script:setWinGen++
  $wasVis = $script:winSettings.IsVisible
  if (-not $wasVis) { $script:winSettings.Show() }
  $script:winSettings.Topmost = $false; $script:winSettings.Topmost = $true
  Sync-SettingsAcrylic
  if (-not $wasVis) {
    $script:settingsWinCard.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
    $script:setWinScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
    $script:setWinScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
    $script:setWinMove.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
    $script:settingsWinCard.Opacity = 0; $script:setWinScale.ScaleX = 0.95; $script:setWinScale.ScaleY = 0.95; $script:setWinMove.Y = 12
    Start-EaseAnim $script:settingsWinCard ([System.Windows.UIElement]::OpacityProperty) 0 1 210 'SwiftOut'
    Start-EaseAnim $script:setWinScale     ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 0.95 1 270 'SpringSoft'
    Start-EaseAnim $script:setWinScale     ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 0.95 1 270 'SpringSoft'
    Start-EaseAnim $script:setWinMove      ([System.Windows.Media.TranslateTransform]::YProperty) 12 0 250 'SwiftOut'
  }
  try {
    if ($script:setHwnd -ne [IntPtr]::Zero) { [Win32Pet]::ForceForeground($script:setHwnd) }
    $script:winSettings.Activate() | Out-Null
  } catch {}
  $script:lastActivity = [DateTime]::UtcNow
  Log "settings window open tab=$($script:activeSetTab)"
}

function Hide-SettingsWindow {
  if (-not $script:winSettings.IsVisible) { Hide-SettingsAcrylic; return }
  $script:setWinGen++
  $script:setWinExpectedGen = $script:setWinGen
  Hide-SettingsAcrylic
  Start-EaseAnim $script:settingsWinCard ([System.Windows.UIElement]::OpacityProperty) 1 0 150 'InOut' {
    try {
      if ($script:setWinExpectedGen -eq $script:setWinGen) {
        $script:winSettings.Hide()
        Hide-SettingsAcrylic
      }
    } catch {}
  }
  Start-EaseAnim $script:setWinScale ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 1 0.96 150 'InOut'
  Start-EaseAnim $script:setWinScale ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 1 0.96 150 'InOut'
  Log 'settings window closed'
}

function Apply-ComicCardLook($pathEl, $padEl, $tbEl, $cardShadow, $txtShadow, [string]$placement, [bool]$isLyrics, [bool]$hovered = $false) {
  $p  = $script:pal; $ff = Get-FontFamilyObj ([string]$script:cfg.fontFamily); $fs = [double]$script:cfg.fontSize; $fg = Resolve-TextBrush
  $tbEl.FontFamily = $ff; $tbEl.FontSize = $fs; $tbEl.LineHeight = $fs * 1.48; $tbEl.Foreground = $fg
  Apply-PadForPlacement $padEl $placement $isLyrics
  if ($isLyrics) {
    $pathEl.Fill = [System.Windows.Media.Brushes]::Transparent; $pathEl.Data = $null
    $cardShadow.Opacity = 0; $padEl.Background = $p.lyricsBg
    $txtShadow.Color = if (Is-BrightBrush $fg) { [System.Windows.Media.Colors]::Black } else { Col '#F0FFFFFF' }
    $txtShadow.BlurRadius = 10; $txtShadow.ShadowDepth = 1; $txtShadow.Opacity = 0.95
    $tbEl.Effect = $txtShadow
  } else {
    $pathEl.Fill = $p.cardBg
    $cardShadow.Color = $p.shadowColor; $cardShadow.Opacity = $p.shadowOp
    $cardShadow.BlurRadius = if ($script:isLightNow) { 26 } else { 30 }
    $padEl.Background = $p.lyricsBg
    $tbEl.Effect = $null
    Refresh-ComicPath $pathEl $padEl $placement $false
  }
}

function Sync-CollapseChevronPlacement {
  $logVis = ($script:logCard.Visibility -eq 'Visible')
  $showTel = [bool]$script:cfg.showTelemetry
  $script:chatTopBtns.Visibility       = if ($logVis) { 'Visible' } else { 'Collapsed' }
  $script:btnTermInline.Visibility     = if ($logVis) { 'Collapsed' } else { 'Visible' }
  $script:btnCollapseInline.Visibility = if ($logVis) { 'Collapsed' } else { 'Visible' }
  $script:logTelBar.Visibility         = if ($logVis -and $showTel) { 'Visible' } else { 'Collapsed' }
  $script:inputTelBar.Visibility       = if ((-not $logVis) -and $showTel) { 'Visible' } else { 'Collapsed' }
}

function Open-SessionInTerminal {
  try {
    $meta = Get-BackendMeta
    $sid = if ($meta -and $meta.sessionId) { [string]$meta.sessionId } else { '' }
    if (-not $sid) {
      Add-History 'claude' '未检测到后台会话 ID，请先等待 ClaudePet 初始化完成。' $true
      return
    }
    # Release warm worker lock so interactive CMD terminal can cleanly take over the exact same session
    try { [IO.File]::AppendAllText($script:InboxFile, "/handoff`r`n", $script:utf8NoBom) } catch {}
    Start-Sleep -Milliseconds 180

    $jsonlPath = Join-Path $script:SessionsDir "$sid.jsonl"
    $sessionFlag = if (Test-Path $jsonlPath) { "--resume $sid" } else { "--session-id $sid" }
    $extra = ''
    if ($meta.model  -and [string]$meta.model  -ne 'default') { $extra += " --model $($meta.model)" }
    if ($meta.effort -and [string]$meta.effort -ne 'default') { $extra += " --effort $($meta.effort)" }
    $shortSid = if ($sid.Length -ge 8) { $sid.Substring(0, 8) } else { $sid }
    $workDir = Resolve-DefaultWorkDir
    $cmdLine = "title ClaudePet - $shortSid & cd /d `"$workDir`" & claude --permission-mode auto $sessionFlag$extra"
    Start-Process cmd.exe -WorkingDirectory $workDir -ArgumentList @('/k', $cmdLine)

    Trigger-PetAnim 'hop' 0.65
    Spawn-Particle '>_ ' '#D77757' ($script:spriteBaseX + 46) 46 6 -28 12 1.0
    Add-History 'claude' "已在终端唤出当前对话（$shortSid），聊完回来发消息会自动同步上下文。" $true
    Log "open terminal sid=$sid resume=$(Test-Path $jsonlPath)"
  } catch {
    Log "ERR open terminal: $($_.Exception.Message)"
  }
}

function Build-LogRow([string]$role, [string]$text, [bool]$withDivider, [bool]$animateIn = $false) {
  $p  = $script:pal; $ff = Get-FontFamilyObj ([string]$script:cfg.fontFamily)
  $fs = [Math]::Max(12.5, [Math]::Min(24.0, [double]$script:cfg.fontSize - 0.5))
  $fg = Resolve-TextBrush

  $rowBorder = New-Object System.Windows.Controls.Border
  $rowBorder.Background = [System.Windows.Media.Brushes]::Transparent
  $rowBorder.Padding = [System.Windows.Thickness]::new(2, 4.5, 2, 4.5)
  if ($withDivider) { $rowBorder.BorderBrush = $p.divider; $rowBorder.BorderThickness = [System.Windows.Thickness]::new(0, 0, 0, 0.8) }

  $tb = New-Object System.Windows.Controls.TextBlock
  $tb.TextWrapping = 'Wrap'; $tb.FontFamily = $ff; $tb.FontSize = $fs; $tb.LineHeight = $fs * 1.46
  if ($role -ne 'me') { $tb.Margin = [System.Windows.Thickness]::new(0, 0, 22, 0) }
  $runRole = New-Object System.Windows.Documents.Run
  if ($role -eq 'me') { $runRole.Text = 'User：'; $runRole.Foreground = $p.roleUser }
  else { $runRole.Text = 'Claude：'; $runRole.Foreground = $p.roleClaude }
  $runRole.FontWeight = [System.Windows.FontWeights]::SemiBold
  $runBody = New-Object System.Windows.Documents.Run
  $runBody.Text = $text; $runBody.Foreground = $fg
  [void]$tb.Inlines.Add($runRole); [void]$tb.Inlines.Add($runBody)

  if ($role -ne 'me') {
    $grid = New-Object System.Windows.Controls.Grid
    [void]$grid.Children.Add($tb)

    $copyBtn = New-Object System.Windows.Controls.Button
    $copyBtn.Style = $script:winBubble.FindResource('GhostIconBtn')
    $copyBtn.Width = 20; $copyBtn.Height = 20
    $copyBtn.HorizontalAlignment = 'Right'; $copyBtn.VerticalAlignment = 'Top'
    $copyBtn.Margin = [System.Windows.Thickness]::new(0, 1, 0, 0)
    $copyBtn.Opacity = 0; $copyBtn.ToolTip = '一键复制此条回复'

    $cp = New-Object System.Windows.Shapes.Path
    $cp.Data = [System.Windows.Media.Geometry]::Parse($script:copyIconGeo)
    $cp.Stroke = $p.labelText; $cp.StrokeThickness = 1.25
    $cp.StrokeStartLineCap = 'Round'; $cp.StrokeEndLineCap = 'Round'; $cp.StrokeLineJoin = 'Round'
    $copyBtn.Content = $cp

    $txtCopy = $text; $cpRef = $cp; $cbRef = $copyBtn
    $copyBtn.Add_Click({ param($s, $e); $e.Handled = $true; Copy-TextWithFeedback $txtCopy $cpRef }.GetNewClosure())
    $rowBorder.Add_MouseEnter({ try { Start-EaseAnim $cbRef ([System.Windows.UIElement]::OpacityProperty) $cbRef.Opacity 0.85 130 'SwiftOut' } catch {} }.GetNewClosure())
    $rowBorder.Add_MouseLeave({ try { Start-EaseAnim $cbRef ([System.Windows.UIElement]::OpacityProperty) $cbRef.Opacity 0 150 'InOut' } catch {} }.GetNewClosure())

    [void]$grid.Children.Add($copyBtn)
    $rowBorder.Child = $grid
  } else {
    $rowBorder.Child = $tb
  }

  if ($animateIn) {
    $mv = New-Object System.Windows.Media.TranslateTransform(0, 8)
    $rowBorder.RenderTransform = $mv; $rowBorder.Opacity = 0.12
    Start-EaseAnim $rowBorder ([System.Windows.UIElement]::OpacityProperty) 0.12 1 300 'SwiftOut'
    Start-EaseAnim $mv        ([System.Windows.Media.TranslateTransform]::YProperty) 8 0 320 'SwiftOut'
  }
  return $rowBorder
}

function Render-Log([bool]$scrollToEnd = $true, [bool]$animateLast = $false) {
  if (-not $script:logPanel) { return }
  $script:logPanel.Children.Clear()
  $script:inlineThinkRow = $null; $script:inlineThinkTb = $null
  $fs = [Math]::Max(12.5, [Math]::Min(24.0, [double]$script:cfg.fontSize - 0.5))
  $script:logScroll.MaxHeight = [Math]::Round($fs * 1.48 * 7.2 + 26)

  $hasThink = ($script:cfg.showReasoning -and ($script:statusText.Length -gt 0))
  if ($script:history.Count -eq 0 -and (-not $hasThink)) {
    $script:logCard.Visibility = 'Collapsed'
    Sync-CollapseChevronPlacement
    return
  }
  $script:logCard.Visibility = 'Visible'
  Sync-CollapseChevronPlacement

  for ($i = 0; $i -lt $script:history.Count; $i++) {
    $h = $script:history[$i]
    $isLast = ($i -eq ($script:history.Count - 1))
    $needDiv = ($i -lt ($script:history.Count - 1)) -or $hasThink
    $row = Build-LogRow $h.role $h.text $needDiv ($animateLast -and $isLast)
    [void]$script:logPanel.Children.Add($row)
  }
  if ($hasThink) { Add-InlineThinkRow }
  if ($scrollToEnd) { try { $script:logScroll.ScrollToEnd() } catch {} }
}

function Add-InlineThinkRow {
  $p  = $script:pal; $ff = Get-FontFamilyObj ([string]$script:cfg.fontFamily)
  $fs = [Math]::Max(12.0, [Math]::Min(20.0, [double]$script:cfg.fontSize - 1.5))

  $row = New-Object System.Windows.Controls.Border
  $row.Padding = [System.Windows.Thickness]::new(2, 5, 2, 4)
  $sp = New-Object System.Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
  $roleTb = New-Object System.Windows.Controls.TextBlock
  $roleTb.Text = 'Claude：'; $roleTb.Foreground = $p.roleClaude; $roleTb.FontWeight = 'SemiBold'; $roleTb.FontFamily = $ff; $roleTb.FontSize = $fs; $roleTb.VerticalAlignment = 'Center'
  $thinkTb = New-Object System.Windows.Controls.TextBlock
  $thinkTb.Text = $script:statusText; $thinkTb.Foreground = $p.thinkFg; $thinkTb.FontFamily = $ff; $thinkTb.FontSize = $fs
  $thinkTb.TextWrapping = 'NoWrap'; $thinkTb.TextTrimming = 'CharacterEllipsis'; $thinkTb.MaxWidth = 286; $thinkTb.VerticalAlignment = 'Center'
  [void]$sp.Children.Add($roleTb); [void]$sp.Children.Add($thinkTb)
  $row.Child = $sp
  $script:inlineThinkRow = $row; $script:inlineThinkTb = $thinkTb
  [void]$script:logPanel.Children.Add($row)

  $mv = New-Object System.Windows.Media.TranslateTransform(0, 6)
  $row.RenderTransform = $mv; $row.Opacity = 0
  Start-EaseAnim $row ([System.Windows.UIElement]::OpacityProperty) 0 1 200 'SwiftOut'
  Start-EaseAnim $mv  ([System.Windows.Media.TranslateTransform]::YProperty) 6 0 220 'SwiftOut'
}

function Update-InlineThinking {
  $hasSt = ($script:cfg.showReasoning -and (-not $script:isHidden) -and ($script:statusText.Length -gt 0))

  if ($script:panelMode -eq 'watch') {
    if ($hasSt) {
      $script:liveStatusTxt.Text = $script:statusText
      if ($script:liveStatusCard.Visibility -ne 'Visible') {
        $script:liveStatusCard.Visibility = 'Visible'
        $script:liveStatusCard.Opacity = 0
        Start-EaseAnim $script:liveStatusCard ([System.Windows.UIElement]::OpacityProperty) 0 1 200 'SwiftOut'
      }
      if (-not $script:winBubble.IsVisible) { $script:winBubble.Show() }
      Update-BubblePos
    } else {
      $script:liveStatusCard.Visibility = 'Collapsed'
      if ((-not $script:shown) -and $script:winBubble.IsVisible) { $script:winBubble.Hide() }
      else { Update-BubblePos }
    }
  } elseif ($script:panelMode -eq 'chat') {
    $script:liveStatusCard.Visibility = 'Collapsed'
    if ($hasSt) {
      if ($null -ne $script:inlineThinkTb) {
        $script:inlineThinkTb.Text = $script:statusText
      } else {
        Render-Log $true $false
      }
      Update-BubblePos
    } else {
      if ($null -ne $script:inlineThinkRow) {
        Render-Log $true $false
        Update-BubblePos
      }
    }
  } else {
    $script:liveStatusCard.Visibility = 'Collapsed'
  }
}

function Apply-Look {
  $script:isLightNow = Resolve-IsLight
  $script:pal = if ($script:isLightNow) { $script:palLight } else { $script:palDark }
  $p = $script:pal; $c = $script:cfg; $isLyrics = ([string]$c.style -eq 'lyrics')

  Render-Outfit ([string]$c.outfit)
  Apply-ComicCardLook $script:pathCurrent  $script:padCurrent  $script:txtCurrent  $script:curShadow $script:curTextShadow $script:currentTailSide $isLyrics $script:bubbleHovered
  Apply-ComicCardLook $script:pathOutgoing $script:padOutgoing $script:txtOutgoing $script:outShadow $script:outTextShadow $script:outTailSide     $isLyrics $false

  $script:closeXPath.Stroke     = $p.labelText
  $script:bubCopyPath.Stroke    = $p.labelText
  $script:termTopPath.Stroke    = $p.labelText
  $script:termInlinePath.Stroke = $p.labelText
  $script:chevTopPath.Stroke    = $p.labelText
  $script:chevInlinePath.Stroke = $p.labelText
  $script:micPath.Stroke        = if ($script:voiceRecording) { Br '#E04848' } else { $p.labelText }
  $script:btnMic.Opacity        = if ($script:cfg.micEnabled) { 1.0 } else { 0.42 }

  # Borderless top-specular elevated surfaces (shadow strictly decoupled onto *ShadowBg for 100% real DirectWrite ClearType!)
  $useAc = [bool]$c.acrylic
  $surfBg = if ($useAc) { $p.cardBgAcrylic } else { $p.cardBg }
  $surfShOp = if ($useAc) { 0.05 } else { $p.shadowOp }
  foreach ($triple in @(
    @($script:liveStatusSurface, $script:liveStatusShadowBg, $script:liveStatusShadow),
    @($script:menuSurface,       $script:menuShadowBg,       $script:menuShadow),
    @($script:logSurface,        $script:logShadowBg,        $script:logShadow),
    @($script:slashSurface,      $script:slashShadowBg,      $script:slashShadow)
  )) {
    $triple[0].Background  = $surfBg
    $triple[0].BorderBrush = $p.specularRim
    $triple[1].Background  = $surfBg
    $triple[2].Color       = $p.shadowColor
    $triple[2].Opacity     = $surfShOp
  }
  # Unified Fluent 2 Mica/Acrylic shell across all floating panels (Agents / Tools / Sessions / Wardrobe / Feed)
  $panelShellBg = if ($useAc) { $p.win11WinBgAc } else { $p.win11WinBg }
  foreach ($triple in @(
    @($script:agentsSurface, $script:agentsShadowBg, $script:agentsShadow),
    @($script:toolsSurface,  $script:toolsShadowBg,  $script:toolsShadow),
    @($script:sessSurface,   $script:sessShadowBg,   $script:sessShadow),
    @($script:wardSurface,   $script:wardShadowBg,   $script:wardShadow),
    @($script:feedSurface,   $script:feedShadowBg,   $script:feedShadow)
  )) {
    $triple[0].Background  = $panelShellBg
    $triple[0].BorderBrush = $p.specularRim
    $triple[1].Background  = $panelShellBg
    $triple[2].Color       = $p.shadowColor
    $triple[2].Opacity     = $surfShOp
  }
  # Standalone Win11 Fluent 2 Settings Window Palette & Cards
  $setBg = if ($useAc) { $p.win11WinBgAc } else { $p.win11WinBg }
  $script:setWinSurface.Background    = $setBg
  $script:setWinSurface.BorderBrush   = $p.specularRim
  $script:setWinShadowBg.Background   = $setBg
  $script:setWinShadow.Color          = $p.shadowColor
  $script:setWinShadow.Opacity        = if ($useAc) { 0.08 } else { $p.shadowOp }
  $script:setSidebar.Background       = $p.win11SideBg
  $script:setBrandTitle.Foreground    = $p.textDefault
  $script:setBrandSub.Foreground      = $p.labelText
  $script:setPageHeading.Foreground   = $p.textDefault
  $script:setClosePath.Stroke         = $p.labelText
  $script:ghLogoPath.Fill             = $p.textDefault
  $script:lblAboutName.Foreground     = $p.textDefault
  $script:aboutVerBadge.Background    = $p.pillActBg; $script:aboutVerTxt.Foreground  = $p.pillActFg
  $script:aboutCoinBadge.Background   = $p.pillActBg; $script:aboutCoinTxt.Foreground = $p.pillActFg
  $script:wardCoinBadge.Background    = $p.pillActBg; $script:wardCoinTxt.Foreground  = $p.pillActFg
  $script:feedCoinBadge.Background    = $p.pillActBg; $script:feedCoinTxt.Foreground  = $p.pillActFg
  $win11CardFill = if ($useAc) { $p.win11CardBgAc } else { $p.win11CardBg }
  foreach ($scCard in $script:setCards) {
    $scCard.Background  = $win11CardFill
    $scCard.BorderBrush = $p.win11CardBd
  }
  $script:liveStatusTxt.Foreground = $p.textDefault
  $script:hoverStatPill.Background = $p.cardBg; $script:hoverStatTxt.Foreground = $p.textDefault

  $script:mnuStatsWrap.Background = $p.pillBg; $script:mnuTelWrap.Background = $p.pillBg; $script:mnuModeBar.Background = $p.pillBg; $script:mnuDiv.Background = $p.divider
  $script:mnuBalTxt.Foreground = $p.roleClaude
  $script:logTelBar.BorderBrush = $p.divider; $script:inputTelBar.BorderBrush = $p.divider
  $script:ctxBarTrack.Background = $p.pillBg; $script:inCtxBarTrack.Background = $p.pillBg
  $script:ctxTxt.Foreground = $p.labelText; $script:inCtxTxt.Foreground = $p.labelText
  $script:telSep.Foreground = $p.placeholder; $script:inTelSep.Foreground = $p.placeholder
  $script:balTxt.Foreground = $p.roleClaude; $script:inBalTxt.Foreground = $p.roleClaude
  $script:setTelReadout.Background = $p.pillBg; $script:setTelTxt.Foreground = $p.labelText
  foreach ($mmb in $script:mnuModeBtns) {
    $isAct = ([string]$mmb.Tag -eq [string]$c.watchMode)
    $mmb.Background = if ($isAct) { $p.pillActBg } else { [System.Windows.Media.Brushes]::Transparent }
    $mmb.Foreground = if ($isAct) { $p.pillActFg } else { $p.labelText }
    $mmb.FontWeight = if ($isAct) { 'SemiBold' } else { 'Normal' }
  }
  $script:mnuMuteTts.Content = if ($c.ttsEnabled) { '🔇  静音播报' } else { '🔊  开启播报' }
  foreach ($mb in @($script:mnuReply, $script:mnuSessions, $script:mnuAgents, $script:mnuTools, $script:mnuSnip, $script:mnuFeed, $script:mnuWardrobe, $script:mnuSettings, $script:mnuMuteTts, $script:mnuHide)) { $mb.Foreground = $p.textDefault }
  $script:mnuQuit.Foreground = $p.dangerFg

  $inBg = if ($useAc) { $p.inputBgAcrylic } else { $p.inputBg }
  $script:inputSurface.Background  = $inBg
  $script:inputSurface.BorderBrush = if ($script:inputBox.IsFocused) { $p.inputFocusRim } else { $p.specularRim }
  $script:inputShadowBg.Background = $inBg
  $script:inputShadow.Color        = $p.shadowColor; $script:inputShadow.Opacity = $surfShOp
  $script:inputBox.FontFamily   = Get-FontFamilyObj ([string]$c.fontFamily)
  Update-InputSlashStyle
  $script:inputPlaceholder.Foreground = $p.placeholder
  $script:attachTxt.Foreground = $p.slashFg; $script:attachClearPath.Stroke = $p.slashFg

  $script:setStatsReadout.Background = $p.pillBg; $script:setStatsTxt.Foreground = $p.labelText
  $script:agentsTitle.Foreground     = $p.textDefault; $script:agentsSub.Foreground = $p.labelText
  $script:toolsTitle.Foreground      = $p.textDefault; $script:toolSourceBox.Background = $p.pillBg; $script:toolSourceTxt.Foreground = $p.labelText
  $script:sessTitle.Foreground       = $p.textDefault
  $script:wardTitle.Foreground       = $p.textDefault; $script:wardSub.Foreground = $p.placeholder
  $script:feedTitle.Foreground       = $p.textDefault; $script:feedStatsBox.Background = $p.pillBg

  $pvFg = Resolve-TextBrush; $pvFs = [Math]::Max(13.0, [Math]::Min(22.0, [double]$c.fontSize))
  $script:setPreviewTxt.FontFamily = Get-FontFamilyObj ([string]$c.fontFamily)
  $script:setPreviewTxt.FontSize   = $pvFs; $script:setPreviewTxt.LineHeight = $pvFs * 1.44; $script:setPreviewTxt.Foreground = $pvFg
  if ($isLyrics) {
    $script:setPreviewBox.Background = [System.Windows.Media.Brushes]::Transparent
    $script:setPreviewBox.BorderBrush = $p.win11CardBd
    $script:setPreviewShadow.Color = if (Is-BrightBrush $pvFg) { [System.Windows.Media.Colors]::Black } else { Col '#F0FFFFFF' }
    $script:setPreviewShadow.BlurRadius = 9; $script:setPreviewShadow.ShadowDepth = 1; $script:setPreviewShadow.Opacity = 0.92
    $script:setPreviewTxt.Effect = $script:setPreviewShadow
  } else {
    $script:setPreviewBox.Background = $win11CardFill; $script:setPreviewBox.BorderBrush = $p.win11CardBd
    $script:setPreviewTxt.Effect = $null
  }

  foreach ($lbl in $script:secLabels)  { $lbl.Foreground = $p.textDefault }
  foreach ($hl  in $script:hintLabels) { $hl.Foreground  = $p.labelText }
  $script:fsVal.Foreground = $p.textDefault; $script:holdVal.Foreground = $p.textDefault

  foreach ($tb in $script:toolBtns)   { Set-GridCardStyle $tb $false }

  Switch-SettingsTab $script:activeSetTab $false
  Set-PillStyle $script:btnPassthrough       $script:clickThrough
  Set-PillStyle $script:btnFont              $false
  Set-PillStyle $script:btnResetPos          $false
  Set-PillStyle $script:btnTestBubble        $false
  Set-PillStyle $script:btnSetToChat         $false
  Set-PillStyle $script:btnCheckUpdate       $true
  Set-PillStyle $script:btnAboutGitHub       $false
  Set-PillStyle $script:btnOpenAgentsFromSet $true
  Set-PillStyle $script:btnAgentsClearDone   $false
  Set-PillStyle $script:btnAgentsOpenSet     $false
  Set-PillStyle $script:btnAgentsClose       $false
  Set-PillStyle $script:btnWardClose         $true
  Set-PillStyle $script:btnFeedClose         $false
  Set-PillStyle $script:btnToolsClose        $false
  Set-PillStyle $script:btnToolSnip          $false
  Set-PillStyle $script:btnToolPomodoro      $false
  Set-PillStyle $script:btnSessClose         $false
  Set-PillStyle $script:btnNewSession        $true

  foreach ($sb in @($script:btnFsMinus, $script:btnFsPlus, $script:btnHoldMinus, $script:btnHoldPlus)) {
    $sb.Background = $p.pillBg; $sb.Foreground = $p.pillFg
  }

  $th = [string]$c.theme
  Set-PillStyle $script:btnThemeAuto      ($th -eq 'auto')
  Set-PillStyle $script:btnThemeLight     ($th -eq 'light')
  Set-PillStyle $script:btnThemeDark      ($th -eq 'dark')
  Set-PillStyle $script:btnStyleBubble    (-not $isLyrics)
  Set-PillStyle $script:btnStyleLyrics    $isLyrics
  Set-PillStyle $script:btnTtsTest        $false

  # Sync all 10 Native Win11 ToggleSwitches cleanly without triggering recursive events
  $script:syncingToggles = $true
  try {
    foreach ($tg in $script:allToggles) {
      $tg.Foreground  = $p.labelText
      $tg.BorderBrush = $p.labelText
    }
    $script:tglAcrylic.IsChecked    = [bool]$c.acrylic
    $script:tglReason.IsChecked     = [bool]$c.showReasoning
    $script:tglTelemetry.IsChecked  = [bool]$c.showTelemetry
    $script:tglMeetingDnd.IsChecked = [bool]$c.meetingDnd
    $script:tglTts.IsChecked        = [bool]$c.ttsEnabled
    $script:tglMic.IsChecked        = [bool]$c.micEnabled
    $script:tglSysAudio.IsChecked   = [bool]$c.sysAudioEnabled
    $script:tglMultiAgent.IsChecked = [bool]$c.multiAgent
    $script:tglStats.IsChecked      = [bool]$c.showStats
    $script:tglAutostart.IsChecked  = (Get-AutostartEnabled)
  } finally { $script:syncingToggles = $false }

  foreach ($scb in $script:scaleBtns) { Set-PillStyle $scb ([Math]::Abs([double]$scb.Tag - [double]$c.petScale) -lt 0.05) }
  foreach ($ab in $script:activityBtns) { Set-PillStyle $ab ([string]$ab.Tag -eq [string]$c.petActivity) }
  Apply-PetScale $false
  foreach ($mab in $script:maxAgentBtns) { Set-PillStyle $mab ([int]$mab.Tag -eq [int]$c.maxAgents) }
  $script:agentPolicyBadge.Background = $p.pillActBg
  $script:agentPolicyTxt.Foreground   = $p.pillActFg
  $script:agentPolicyTxt.Text         = if ([string]$c.backendMode -eq 'window') { '弹出独立终端' } else { '静默后台不弹窗' }
  foreach ($vb in $script:voiceBtns) { Set-PillStyle $vb ([string]$vb.Tag -eq [string]$c.ttsVoice) }
  foreach ($hb in $script:hkBtns)    { Set-PillStyle $hb ([string]$hb.Tag -eq [string]$c.micHotkey) }
  $hkLabel = switch ([string]$c.micHotkey) { 'f4' { 'F4' } 'altv' { 'Alt+V' } default { '右 Ctrl' } }
  $script:btnMic.ToolTip = if ($c.micEnabled) { "按住说话 / 单击开关（全局按住 $hkLabel）" } else { '语音输入已关闭（在设置→语音中开启）' }
  $wm = [string]$c.watchMode
  foreach ($mb in $script:modeBtns) { Set-PillStyle $mb ([string]$mb.Tag -eq $wm) }
  foreach ($ib in $script:intervalBtns) { Set-PillStyle $ib ([int]$ib.Tag -eq [int]$c.intervalSec) }
  $script:intervalSubRow.Visibility = if ($wm -eq 'interval') { 'Visible' } else { 'Collapsed' }
  $script:hintFreq.Text = switch ($wm) {
    'smart'    { '自动识别游戏(10-20s)/追剧/工作学习，画面不变本地跳过，拒绝废话' }
    'reactive' { '完全静默待机，只在你发消息或饱食/心情极低时响应（零打扰）' }
    'game'     { '每 10-20 秒高频实时看屏，适合 FPS/动作游戏像开黑队友一样聊' }
    'interval' { '按固定间隔看屏，同样启用画面无变化跳过与防废话过滤' }
    default    { '自动识别场景节奏，画面无变化本地跳过' }
  }
  Set-PillStyle $script:btnBackTray   ([string]$c.backendMode -eq 'tray')
  Set-PillStyle $script:btnBackWindow ([string]$c.backendMode -eq 'window')

  $script:fsVal.Text = [string][int]$c.fontSize; $script:holdVal.Text = ([string][int]$c.holdSec) + 's'
  $nm = $script:fontNames[[string]$c.fontFamily]; if (-not $nm) { $nm = [string]$c.fontFamily }
  $script:btnFont.Content = "$nm ▸"

  $curHex = ([string]$c.textColor).ToLowerInvariant()
  foreach ($sw in $script:swatches) {
    if (([string]$sw.Tag).ToLowerInvariant() -eq $curHex) { $sw.BorderBrush = $p.swatchRing; $sw.BorderThickness = [System.Windows.Thickness]::new(2.2) }
    else { $sw.BorderBrush = [System.Windows.Media.Brushes]::Transparent; $sw.BorderThickness = [System.Windows.Thickness]::new(0) }
  }

  Update-StatDisplays
  Update-TelemetryDisplays
  Update-InlineThinking
  if ($script:panelMode -eq 'chat')     { Render-Log $false $false }
  if ($script:panelMode -eq 'agents')   { Populate-AgentsPanel }
  if ($script:panelMode -eq 'tools')    { Refresh-ToolSourcePreview }
  if ($script:panelMode -eq 'sessions') { Populate-SessionsPanel }
  if ($script:panelMode -eq 'wardrobe') { Render-WardrobePage $script:wardPage 0 }
  if ($script:panelMode -eq 'feed')     { Render-FeedPage $script:feedPage 0 }
  Update-BubblePos
  Sync-SettingsAcrylic
  Log "apply theme=$($c.theme) fs=$([int]$c.fontSize) font=$($c.fontFamily) iv=$([int]$c.intervalSec) multiAgent=$($c.multiAgent)"
}

function Add-History([string]$role, [string]$text, [bool]$animateNew = $false) {
  [void]$script:history.Add([pscustomobject]@{ role = $role; text = $text })
  if ($script:history.Count -gt 120) { $script:history.RemoveAt(0) }
  if ($script:panelMode -eq 'chat') { Render-Log $true $animateNew; Update-BubblePos }
}

# ---- Panel Mode Coordinator (Watch | Chat | Settings | Tools | Sessions | Wardrobe | Feed) ----
function Apply-Passthrough-Style([IntPtr]$h, [bool]$pass) {
  if ($h -eq [IntPtr]::Zero) { return }
  try {
    $ex = [Win32Pet]::GetWindowLong($h, -20)
    if ($pass) { $ex = $ex -bor 0x20 -bor 0x08000000 } else { $ex = $ex -band (-bnot 0x20) -band (-bnot 0x08000000) }
    [Win32Pet]::SetWindowLong($h, -20, $ex) | Out-Null
  } catch {}
}
function Set-Passthrough([bool]$pass) {
  $script:clickThrough = $pass
  Apply-Passthrough-Style $script:petHwnd $pass; Apply-Passthrough-Style $script:bubHwnd $pass
  if ($pass -and $script:panelMode -ne 'watch') { Set-PanelMode 'watch' }
}

function Hide-ContextMenu { if ($script:winMenu.IsVisible) { $script:winMenu.Hide() }; Sync-AcrylicBackdrops }

function Show-ContextMenu {
  if ($script:isHidden -or $script:clickThrough) { return }
  Update-StatDisplays
  $cur = Get-CursorDip; $area = [System.Windows.SystemParameters]::WorkArea
  if (-not $script:winMenu.IsVisible) { $script:winMenu.Show() }
  $script:winMenu.UpdateLayout()
  $mw = $script:winMenu.ActualWidth; $mh = $script:winMenu.ActualHeight
  $mx = $cur.X - 18; $my = $cur.Y - 14
  if ($mx + $mw -gt $area.Right + 10)  { $mx = $cur.X - $mw + 18 }
  if ($my + $mh -gt $area.Bottom + 10) { $my = $cur.Y - $mh + 14 }
  if ($mx -lt $area.Left - 10) { $mx = $area.Left - 10 }
  if ($my -lt $area.Top - 10)  { $my = $area.Top - 10 }
  $script:winMenu.Left = $mx; $script:winMenu.Top = $my
  Sync-AcrylicBackdrops

  $script:menuCard.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
  $script:menuScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
  $script:menuScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
  $script:menuMove.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
  $script:menuCard.Opacity = 0; $script:menuScale.ScaleX = 0.90; $script:menuScale.ScaleY = 0.90; $script:menuMove.Y = -8
  Start-EaseAnim $script:menuCard  ([System.Windows.UIElement]::OpacityProperty) 0 1 170 'SwiftOut'
  Start-EaseAnim $script:menuScale ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 0.90 1 250 'Spring'
  Start-EaseAnim $script:menuScale ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 0.90 1 250 'Spring'
  Start-EaseAnim $script:menuMove  ([System.Windows.Media.TranslateTransform]::YProperty) -8 0 230 'SwiftOut'
  try {
    if ($script:menuHwnd -ne [IntPtr]::Zero) { [Win32Pet]::ForceForeground($script:menuHwnd) }
    $script:winMenu.Activate() | Out-Null
  } catch {}
}

function Animate-PanelSpringIn($el, $mv, $sc) {
  $el.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
  $mv.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
  $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
  $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
  $el.Opacity = 0; $mv.Y = -12; $sc.ScaleX = 0.93; $sc.ScaleY = 0.93
  Start-EaseAnim $el ([System.Windows.UIElement]::OpacityProperty) 0 1 220 'SwiftOut'
  Start-EaseAnim $mv ([System.Windows.Media.TranslateTransform]::YProperty) -12 0 320 'SwiftOut'
  Start-EaseAnim $sc ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 0.93 1 340 'Spring'
  Start-EaseAnim $sc ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 0.93 1 340 'Spring'
}

function Get-ActivePanelElement([string]$m) {
  switch ($m) {
    'chat'     { return @($script:chatDrawer,    $script:drawerMove, $script:drawerScale) }
    'agents'   { return @($script:agentsPanel,   $script:agentsMove, $script:agentsScale) }
    'tools'    { return @($script:toolsPanel,    $script:toolsMove,  $script:toolsScale) }
    'sessions' { return @($script:sessionsPanel, $script:sessMove,   $script:sessScale) }
    'wardrobe' { return @($script:wardrobePanel, $script:wardMove,   $script:wardScale) }
    'feed'     { return @($script:feedPanel,     $script:feedMove,   $script:feedScale) }
    default    { return $null }
  }
}

function Collapse-AllPanels {
  $script:liveHost.Visibility      = 'Collapsed'
  $script:cardCurrent.Visibility   = 'Collapsed'
  $script:cardOutgoing.Visibility  = 'Collapsed'
  $script:chatDrawer.Visibility    = 'Collapsed'
  $script:slashPopup.Visibility    = 'Collapsed'
  $script:agentsPanel.Visibility   = 'Collapsed'
  $script:toolsPanel.Visibility    = 'Collapsed'
  $script:sessionsPanel.Visibility = 'Collapsed'
  $script:wardrobePanel.Visibility = 'Collapsed'
  $script:feedPanel.Visibility     = 'Collapsed'
}

function Set-PanelMode([string]$mode) {
  Hide-ContextMenu
  if ($script:isHidden) { return }
  $prevMode = $script:panelMode
  if ($prevMode -eq 'wardrobe' -and $mode -ne 'wardrobe' -and $script:tryOnOutfit) {
    # Revert locked try-on preview back to owned outfit!
    $script:tryOnOutfit = ''
    Render-Outfit ([string]$script:cfg.outfit)
  }
  if ($mode -ne 'watch' -and $script:clickThrough) {
    $script:clickThrough = $false
    Apply-Passthrough-Style $script:petHwnd $false; Apply-Passthrough-Style $script:bubHwnd $false
  }
  $script:panelMode = $mode
  $script:drawerGen++
  $script:lastActivity = [DateTime]::UtcNow
  if ($mode -ne 'chat') { Remove-Item $script:TypingFile -Force -ErrorAction SilentlyContinue }

  if ($mode -eq 'watch') {
    Hide-AcrylicBackdrops
    $prevTuple = Get-ActivePanelElement $prevMode
    if ($null -ne $prevTuple -and $prevTuple[0].Visibility -eq 'Visible') {
      $script:drawerExpectedGen = $script:drawerGen
      Start-EaseAnim $prevTuple[0] ([System.Windows.UIElement]::OpacityProperty) 1 0 180 'InOut' {
        try {
          if ($script:panelMode -eq 'watch' -and $script:drawerExpectedGen -eq $script:drawerGen) {
            Collapse-AllPanels
            if ($script:shown -and ($script:currentText.Length -gt 0)) {
              $script:liveHost.Visibility = 'Visible'; $script:cardCurrent.Visibility = 'Visible'
              $script:cardCurrent.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null); $script:cardCurrent.Opacity = 1
              $script:curMove.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null); $script:curMove.Y = 0
              $script:curScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null); $script:curScale.ScaleX = 1
              $script:curScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null); $script:curScale.ScaleY = 1
              $script:hideAt = [DateTime]::UtcNow.AddMilliseconds([double]$script:cfg.holdSec * 1000)
              Update-BubblePos
            } else { Update-InlineThinking }
          }
        } catch {}
      }
      Start-EaseAnim $prevTuple[1] ([System.Windows.Media.TranslateTransform]::YProperty) 0 -8 180 'InOut'
      Start-EaseAnim $prevTuple[2] ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 1 0.96 180 'InOut'
      Start-EaseAnim $prevTuple[2] ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 1 0.96 180 'InOut'
    } else {
      Collapse-AllPanels
      if ($script:shown -and ($script:currentText.Length -gt 0)) {
        $script:liveHost.Visibility = 'Visible'; $script:cardCurrent.Visibility = 'Visible'
        if (-not $script:winBubble.IsVisible) { $script:winBubble.Show() }
        Update-BubblePos
      } else { Update-InlineThinking }
    }
  } else {
    $script:bubbleGen++
    Collapse-AllPanels
    $script:liveStatusCard.Visibility = 'Collapsed'
    if (-not $script:winBubble.IsVisible) { $script:winBubble.Show() }
    $tuple = Get-ActivePanelElement $mode
    $tuple[0].Visibility = 'Visible'
    switch ($mode) {
      'chat'     { Render-Log $true $false; Update-BubblePos; Animate-PanelSpringIn $tuple[0] $tuple[1] $tuple[2] }
      'agents'   { Populate-AgentsPanel; Update-BubblePos; Animate-PanelSpringIn $tuple[0] $tuple[1] $tuple[2] }
      'tools'    { Refresh-ToolSourcePreview; Update-BubblePos; Animate-PanelSpringIn $tuple[0] $tuple[1] $tuple[2] }
      'sessions' { Populate-SessionsPanel; Update-BubblePos; Animate-PanelSpringIn $tuple[0] $tuple[1] $tuple[2] }
      'wardrobe' { $script:tryOnOutfit = ''; Render-WardrobePage $script:wardPage 0; Update-BubblePos; Animate-PanelSpringIn $tuple[0] $tuple[1] $tuple[2] }
      'feed'     { Update-StatDisplays; Render-FeedPage $script:feedPage 0; Update-BubblePos; Animate-PanelSpringIn $tuple[0] $tuple[1] $tuple[2] }
    }
    try {
      if ($script:bubHwnd -ne [IntPtr]::Zero) { [Win32Pet]::ForceForeground($script:bubHwnd) }
      $script:winBubble.Activate() | Out-Null
      if ($mode -eq 'chat') {
        $script:inputBox.Focus() | Out-Null
        [System.Windows.Input.Keyboard]::Focus($script:inputBox) | Out-Null
      }
    } catch {}
  }
  Update-StatDisplays
  Log "panelMode=$mode"
}

function Set-PetHidden([bool]$hide) {
  Hide-ContextMenu
  $script:isHidden = $hide
  if ($hide) {
    Hide-SettingsWindow
    Hide-AcrylicBackdrops
    try { [IO.File]::WriteAllText($script:PauseFile, 'paused', $script:utf8NoBom) } catch {}
    $script:statusText = ''; $script:panelMode = 'watch'; $script:shown = $false
    $script:animTimer.Stop()
    if ($script:winBubble.IsVisible) { $script:winBubble.Hide() }
    if ($script:winPet.IsVisible)    { $script:winPet.Hide() }
    if ($null -ne $script:trayIcon)  { $script:trayIcon.Text = 'ClaudePet — 已隐身待机' }
    Rebuild-TrayMenu
    Log 'pet hidden'
  } else {
    Remove-Item $script:PauseFile -Force -ErrorAction SilentlyContinue
    $script:lastActivity = [DateTime]::UtcNow
    if (-not $script:winPet.IsVisible) { $script:winPet.Show() }
    Update-PetPos
    $script:animTimer.Start()
    Trigger-PetAnim 'enter' 0.92
    if ($null -ne $script:trayIcon) { $script:trayIcon.Text = 'ClaudePet — 运行中' }
    Rebuild-TrayMenu
    Log 'pet enabled'
  }
}

# ---- Comic Bubble Transitions (iOS Spring) ----
function Show-LiveBubble([string]$text) {
  if ($script:isHidden) { return }
  $hadVisible = ($script:shown -and ($script:panelMode -eq 'watch') -and ($script:cardCurrent.Visibility -eq 'Visible') -and ($script:currentText.Length -gt 0))
  $oldText = $script:currentText
  $script:currentText = $text; $script:shown = $true
  $script:hideAt = [DateTime]::UtcNow.AddMilliseconds([double]$script:cfg.holdSec * 1000)
  $script:lastActivity = [DateTime]::UtcNow
  $script:bubbleGen++

  if ($script:panelMode -ne 'watch') {
    $script:txtCurrent.Text = $text
    return
  }

  $script:liveStatusCard.Visibility = 'Collapsed'
  $script:liveHost.Visibility = 'Visible'
  $script:drawerGen++
  if (-not $script:winBubble.IsVisible) { $script:winBubble.Show() }
  $isLyrics = ([string]$script:cfg.style -eq 'lyrics')

  if ($hadVisible) {
    $script:outGen++; $script:outTailSide = $script:currentTailSide
    $script:txtOutgoing.Text = $oldText
    Apply-ComicCardLook $script:pathOutgoing $script:padOutgoing $script:txtOutgoing $script:outShadow $script:outTextShadow $script:outTailSide $isLyrics $false
    $script:cardOutgoing.Visibility = 'Visible'
    $script:cardOutgoing.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null); $script:cardOutgoing.Opacity = 1
    $script:outMove.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null); $script:outMove.Y = 0
    $script:outScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null); $script:outScale.ScaleX = 1
    $script:outScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null); $script:outScale.ScaleY = 1
    $script:winBubble.UpdateLayout(); Refresh-ComicPath $script:pathOutgoing $script:padOutgoing $script:outTailSide $isLyrics

    $script:outExpectedGen = $script:outGen
    Start-EaseAnim $script:cardOutgoing ([System.Windows.UIElement]::OpacityProperty) 1 0 240 'InOut' {
      try { if ($script:outExpectedGen -eq $script:outGen) { $script:cardOutgoing.Visibility = 'Collapsed'; Update-BubblePos } } catch {}
    }
    Start-EaseAnim $script:outMove  ([System.Windows.Media.TranslateTransform]::YProperty) 0 -18 240 'InOut'
    Start-EaseAnim $script:outScale ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 1 0.94 240 'InOut'
    Start-EaseAnim $script:outScale ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 1 0.94 240 'InOut'
  } else { $script:cardOutgoing.Visibility = 'Collapsed' }

  $script:txtCurrent.Text = $text
  $script:cardCurrent.Visibility = 'Visible'
  $script:cardCurrent.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
  $script:curMove.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
  $script:curScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
  $script:curScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
  $script:cardCurrent.Opacity = 0; $script:curMove.Y = 14; $script:curScale.ScaleX = 0.90; $script:curScale.ScaleY = 0.90

  Apply-ComicCardLook $script:pathCurrent $script:padCurrent $script:txtCurrent $script:curShadow $script:curTextShadow $script:currentTailSide $isLyrics $script:bubbleHovered
  Update-BubblePos

  Start-EaseAnim $script:cardCurrent ([System.Windows.UIElement]::OpacityProperty) 0 1 240 'SwiftOut'
  Start-EaseAnim $script:curMove     ([System.Windows.Media.TranslateTransform]::YProperty) 14 0 320 'SwiftOut'
  Start-EaseAnim $script:curScale    ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 0.90 1 350 'Spring'
  Start-EaseAnim $script:curScale    ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 0.90 1 350 'Spring'
}

function Deliver-ClaudeReply([string]$rawText) {
  if ($script:isHidden) { return }
  $single = ($rawText -replace '\|\|', '，' -replace "`r?`n+", ' ').Trim()
  if ($single.Length -eq 0) { return }

  # Replace inline thinking seamlessly with the permanent reply text (animated!)
  $script:statusText = ''
  Add-PetStats 3 0
  Add-History 'claude' $single $true
  Show-LiveBubble $single
  $talkSec = [Math]::Max(1.15, [Math]::Min(2.5, 0.75 + $single.Length * 0.038))
  if (-not $script:isDragging) {
    if ($single -like '⚡ 后台 Agent*已完成*') {
      Trigger-PetAnim 'super_jump' 1.15
      Spawn-Particle '🎉' '#FFD966' ($script:spriteBaseX + 26) 44 -16 -38 15 1.3
      Spawn-Particle '⚡' '#E09B3D' ($script:spriteBaseX + 54) 38 0   -42 15 1.3
      Spawn-Particle '✨' '#FF9EC4' ($script:spriteBaseX + 80) 44 16  -38 14 1.25
    } else {
      Trigger-PetAnim 'talk' $talkSec
    }
  }
  Log "show: $single"
}

function Hide-LiveBubbleAnimated {
  if ((-not $script:shown) -or ($script:panelMode -ne 'watch')) { return }
  $script:shown = $false; $script:fadeOutGen = $script:bubbleGen
  Start-EaseAnim $script:cardCurrent ([System.Windows.UIElement]::OpacityProperty) 1 0 260 'InOut' {
    try {
      if ((-not $script:shown) -and ($script:panelMode -eq 'watch') -and ($script:fadeOutGen -eq $script:bubbleGen)) {
        $script:cardCurrent.Visibility  = 'Collapsed'
        $script:cardOutgoing.Visibility = 'Collapsed'
        $script:liveHost.Visibility     = 'Collapsed'
        if ($script:liveStatusCard.Visibility -ne 'Visible' -and $script:winBubble.IsVisible) { $script:winBubble.Hide() }
      }
    } catch {}
  }
  Start-EaseAnim $script:curMove  ([System.Windows.Media.TranslateTransform]::YProperty) 0 -10 260 'InOut'
  Start-EaseAnim $script:curScale ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 1 0.93 260 'InOut'
  Start-EaseAnim $script:curScale ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 1 0.93 260 'InOut'
  Log 'fade out'
}

# ---- Slash Command '/' Highlight & Autocomplete Engine ----
$script:slashCatalog = @(
  @{ cmd = '/agents';   insert = '/agents';    desc = '打开后台多 Agent 任务看板';   autoSend = $true  },
  @{ cmd = '/balance';  insert = '/balance';   desc = '刷新并查看 API 余额与上下文'; autoSend = $true  },
  @{ cmd = '/resume';   insert = '/resume';    desc = '切换历史对话上下文';          autoSend = $true  },
  @{ cmd = '/clear';    insert = '/clear';     desc = '清空上下文开启全新对话';      autoSend = $true  },
  @{ cmd = '/model';    insert = '/model ';    desc = '查看或切换 Claude 模型';      autoSend = $false },
  @{ cmd = '/effort';   insert = '/effort ';   desc = '调整推理强度 (low/med/high)'; autoSend = $false },
  @{ cmd = '/remind';   insert = '/remind 10m '; desc = '设倒计时提醒 (如 10m 喝水)'; autoSend = $false },
  @{ cmd = '/pomodoro'; insert = '/pomodoro';  desc = '启动 25 分钟专注番茄钟';      autoSend = $true  },
  @{ cmd = '/compact';  insert = '/compact';   desc = '压缩当前对话上下文';          autoSend = $true  },
  @{ cmd = '/cost';     insert = '/cost';      desc = '查看当前会话轮数与估算消耗';  autoSend = $true  },
  @{ cmd = '/status';   insert = '/status';    desc = '查看会话、模型与陪伴模式';    autoSend = $true  },
  @{ cmd = '/help';     insert = '/help';      desc = '显示全部支持斜杠指令';        autoSend = $true  }
)
$script:slashMatches  = @()
$script:slashSelIdx   = 0
$script:slashRowBtns  = @()

function Update-InputSlashStyle {
  if ($null -eq $script:inputBox -or $null -eq $script:pal) { return }
  $raw = $script:inputBox.Text
  if ($raw.StartsWith('/')) {
    $script:inputBox.Foreground = $script:pal.slashFg
    $script:inputBox.FontWeight = [System.Windows.FontWeights]::SemiBold
  } else {
    $script:inputBox.Foreground = $script:pal.textDefault
    $script:inputBox.FontWeight = [System.Windows.FontWeights]::Normal
  }
}

function Hide-SlashPopup {
  $script:slashMatches = @()
  $script:slashRowBtns = @()
  if ($script:slashPopup.Visibility -ne 'Collapsed') {
    $script:slashPopup.Visibility = 'Collapsed'
    Update-BubblePos
  }
}

function Highlight-SlashRow {
  $p = $script:pal
  for ($i = 0; $i -lt $script:slashRowBtns.Count; $i++) {
    $b = $script:slashRowBtns[$i]
    if ($i -eq $script:slashSelIdx) {
      $b.Background = $p.pillActBg
    } else {
      $b.Background = [System.Windows.Media.Brushes]::Transparent
    }
  }
}

function Apply-SlashSelection([int]$idx) {
  if ($idx -lt 0 -or $idx -ge $script:slashMatches.Count) { return }
  $item = $script:slashMatches[$idx]
  Hide-SlashPopup
  $script:inputBox.Text = $item.insert
  $script:inputBox.CaretIndex = $script:inputBox.Text.Length
  if ($item.autoSend) { Send-Chat } else { $script:inputBox.Focus() | Out-Null }
}

function Update-SlashPopup {
  $raw = $script:inputBox.Text
  if (-not $raw.StartsWith('/') -or $raw.Contains(' ') -or $raw.Contains("`n")) {
    Hide-SlashPopup
    return
  }
  $q = $raw.ToLowerInvariant()
  $hits = @($script:slashCatalog | Where-Object { $_.cmd.StartsWith($q) } | Select-Object -First 6)
  if ($hits.Count -eq 0) { Hide-SlashPopup; return }
  $script:slashMatches = $hits
  if ($script:slashSelIdx -ge $hits.Count) { $script:slashSelIdx = 0 }

  $script:slashList.Children.Clear()
  $script:slashRowBtns = @()
  $p = $script:pal
  $cardStyle = $script:winBubble.FindResource('GridCardBtn')
  for ($i = 0; $i -lt $hits.Count; $i++) {
    $it = $hits[$i]
    $btn = New-Object System.Windows.Controls.Button
    $btn.Style = $cardStyle
    $btn.Tag = $i
    $btn.Margin = [System.Windows.Thickness]::new(0, 1, 0, 1)
    $btn.Padding = [System.Windows.Thickness]::new(10, 5.5, 10, 5.5)
    $btn.Background = if ($i -eq $script:slashSelIdx) { $p.pillActBg } else { [System.Windows.Media.Brushes]::Transparent }
    $g = New-Object System.Windows.Controls.Grid
    $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = [System.Windows.GridLength]::Auto
    $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)

    $tCmd = New-Object System.Windows.Controls.TextBlock
    $tCmd.Text = $it.cmd; $tCmd.Foreground = $p.slashFg; $tCmd.FontWeight = 'SemiBold'; $tCmd.FontSize = 12.5
    $tCmd.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Consolas, Microsoft YaHei UI'
    $tCmd.Margin = [System.Windows.Thickness]::new(0, 0, 12, 0); $tCmd.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($tCmd, 0)

    $tDesc = New-Object System.Windows.Controls.TextBlock
    $tDesc.Text = $it.desc; $tDesc.Foreground = $p.labelText; $tDesc.FontSize = 11.5; $tDesc.VerticalAlignment = 'Center'
    $tDesc.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    $tDesc.TextTrimming = 'CharacterEllipsis'
    [System.Windows.Controls.Grid]::SetColumn($tDesc, 1)

    [void]$g.Children.Add($tCmd); [void]$g.Children.Add($tDesc)
    $btn.Content = $g
    $btn.Add_Click({ param($s, $e); try { Apply-SlashSelection ([int]$s.Tag) } catch {} })
    [void]$script:slashList.Children.Add($btn)
    $script:slashRowBtns += $btn
  }

  $wasCollapsed = ($script:slashPopup.Visibility -ne 'Visible')
  $script:slashPopup.Visibility = 'Visible'
  if ($wasCollapsed) {
    $script:slashPopup.Opacity = 0; $script:slashMove.Y = -6
    Start-EaseAnim $script:slashPopup ([System.Windows.UIElement]::OpacityProperty) 0 1 170 'SwiftOut'
    Start-EaseAnim $script:slashMove  ([System.Windows.Media.TranslateTransform]::YProperty) -6 0 210 'SwiftOut'
  }
  Update-BubblePos
}

# ---- Pending Attachment (File Drop & HD Region Snip) ----
$script:pendingAttachKind  = ''   # 'ATTACH' | 'REGION'
$script:pendingAttachPath  = ''
$script:pendingAttachLabel = ''

function Set-PendingAttachment([string]$kind, [string]$path, [string]$label) {
  $script:pendingAttachKind  = $kind
  $script:pendingAttachPath  = $path
  $script:pendingAttachLabel = $label
  $script:attachTxt.Text = "📎 $label"
  $script:attachBar.Visibility = 'Visible'
  if ($script:panelMode -ne 'chat') { Set-PanelMode 'chat' } else { Update-BubblePos }
  try {
    $script:inputBox.Focus() | Out-Null
    [System.Windows.Input.Keyboard]::Focus($script:inputBox) | Out-Null
  } catch {}
}

function Clear-PendingAttachment {
  $script:pendingAttachKind  = ''
  $script:pendingAttachPath  = ''
  $script:pendingAttachLabel = ''
  $script:attachBar.Visibility = 'Collapsed'
  Update-BubblePos
}

# ---- HD Screen Region Snip Overlay (Ctrl+Alt+S / Tools / Menu) ----
function Start-RegionSnip {
  try {
    Hide-ContextMenu
    if ($script:panelMode -ne 'watch') { Set-PanelMode 'watch' }
    $wasPetVis = $script:winPet.IsVisible
    $wasBubVis = $script:winBubble.IsVisible
    Hide-AcrylicBackdrops
    if ($wasBubVis) { $script:winBubble.Hide() }

    $area = [System.Windows.SystemParameters]::VirtualScreenWidth
    $snipWin = New-Object System.Windows.Window
    $snipWin.WindowStyle = 'None'; $snipWin.AllowsTransparency = $true; $snipWin.Topmost = $true
    $snipWin.ShowInTaskbar = $false; $snipWin.ResizeMode = 'NoResize'; $snipWin.Cursor = [System.Windows.Input.Cursors]::Cross
    $snipWin.Background = Br '#42121010'
    $snipWin.Left   = [System.Windows.SystemParameters]::VirtualScreenLeft
    $snipWin.Top    = [System.Windows.SystemParameters]::VirtualScreenTop
    $snipWin.Width  = [System.Windows.SystemParameters]::VirtualScreenWidth
    $snipWin.Height = [System.Windows.SystemParameters]::VirtualScreenHeight

    $cv = New-Object System.Windows.Controls.Canvas
    $hint = New-Object System.Windows.Controls.Border
    $hint.CornerRadius = New-Object System.Windows.CornerRadius(10); $hint.Background = Br '#D81A1B22'; $hint.Padding = [System.Windows.Thickness]::new(14, 7, 14, 7)
    $ht = New-Object System.Windows.Controls.TextBlock
    $ht.Text = '✂ 拖动框选高清截图区域发给 Claude · Esc 取消'; $ht.Foreground = [System.Windows.Media.Brushes]::White
    $ht.FontSize = 13; $ht.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI'
    $hint.Child = $ht
    [System.Windows.Controls.Canvas]::SetLeft($hint, ($snipWin.Width / 2) - 160)
    [System.Windows.Controls.Canvas]::SetTop($hint, 26)
    [void]$cv.Children.Add($hint)

    $selRect = New-Object System.Windows.Shapes.Rectangle
    $selRect.Stroke = Br '#EB8C6C'; $selRect.StrokeThickness = 2; $selRect.Fill = Br '#18FFFFFF'; $selRect.Visibility = 'Collapsed'
    [void]$cv.Children.Add($selRect)

    $dimBadge = New-Object System.Windows.Controls.Border
    $dimBadge.CornerRadius = New-Object System.Windows.CornerRadius(6); $dimBadge.Background = Br '#E61A1B22'; $dimBadge.Padding = [System.Windows.Thickness]::new(7, 2.5, 7, 2.5); $dimBadge.Visibility = 'Collapsed'
    $dimTxt = New-Object System.Windows.Controls.TextBlock; $dimTxt.Foreground = [System.Windows.Media.Brushes]::White; $dimTxt.FontSize = 11.5; $dimTxt.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Consolas'
    $dimBadge.Child = $dimTxt
    [void]$cv.Children.Add($dimBadge)
    $snipWin.Content = $cv

    $st = @{ down = $false; x0 = 0.0; y0 = 0.0; rx = 0.0; ry = 0.0; rw = 0.0; rh = 0.0; ok = $false; p0 = $null; p1 = $null }
    $snipWin.Add_KeyDown({ param($s, $e); if ($e.Key -eq [System.Windows.Input.Key]::Escape) { $snipWin.Close() } }.GetNewClosure())
    $snipWin.Add_MouseRightButtonUp({ $snipWin.Close() }.GetNewClosure())
    $snipWin.Add_MouseLeftButtonDown({
      param($s, $e)
      $pt = $e.GetPosition($cv)
      $st.down = $true; $st.x0 = $pt.X; $st.y0 = $pt.Y; $st.p0 = $snipWin.PointToScreen($pt)
      [System.Windows.Controls.Canvas]::SetLeft($selRect, $pt.X); [System.Windows.Controls.Canvas]::SetTop($selRect, $pt.Y)
      $selRect.Width = 0; $selRect.Height = 0; $selRect.Visibility = 'Visible'; $dimBadge.Visibility = 'Visible'
      $cv.CaptureMouse() | Out-Null
    }.GetNewClosure())
    $snipWin.Add_MouseMove({
      param($s, $e)
      if (-not $st.down) { return }
      $pt = $e.GetPosition($cv)
      $x = [Math]::Min($st.x0, $pt.X); $y = [Math]::Min($st.y0, $pt.Y)
      $w = [Math]::Abs($pt.X - $st.x0); $h = [Math]::Abs($pt.Y - $st.y0)
      $st.rx = $x; $st.ry = $y; $st.rw = $w; $st.rh = $h; $st.p1 = $snipWin.PointToScreen($pt)
      [System.Windows.Controls.Canvas]::SetLeft($selRect, $x); [System.Windows.Controls.Canvas]::SetTop($selRect, $y)
      $selRect.Width = $w; $selRect.Height = $h
      $dimTxt.Text = "$([int]$w) × $([int]$h)"
      [System.Windows.Controls.Canvas]::SetLeft($dimBadge, $x); [System.Windows.Controls.Canvas]::SetTop($dimBadge, [Math]::Max(4, $y - 24))
    }.GetNewClosure())
    $snipWin.Add_MouseLeftButtonUp({
      param($s, $e)
      if (-not $st.down) { return }
      $st.down = $false
      if ($cv.IsMouseCaptured) { $cv.ReleaseMouseCapture() }
      $st.p1 = $snipWin.PointToScreen($e.GetPosition($cv))
      if ($st.rw -ge 16 -and $st.rh -ge 16) { $st.ok = $true }
      $snipWin.Close()
    }.GetNewClosure())

    $null = $snipWin.ShowDialog()
    if ($st.ok -and $null -ne $st.p0 -and $null -ne $st.p1) {
      Start-Sleep -Milliseconds 80
      $px = [int][Math]::Min($st.p0.X, $st.p1.X)
      $py = [int][Math]::Min($st.p0.Y, $st.p1.Y)
      $pw = [int][Math]::Abs($st.p1.X - $st.p0.X)
      $ph = [int][Math]::Abs($st.p1.Y - $st.p0.Y)
      if ($pw -ge 16 -and $ph -ge 16) {
        $cropPath = Join-Path $PSScriptRoot 'region_crop.png'
        $bmp = New-Object System.Drawing.Bitmap($pw, $ph)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($px, $py, 0, 0, (New-Object System.Drawing.Size($pw, $ph)))
        $g.Dispose()
        $bmp.Save($cropPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        Bring-PetToFront $false
        Set-PendingAttachment 'REGION' $cropPath "局部高清截图 (${pw}×${ph})"
        Log "region snip ${pw}x${ph} -> $cropPath"
      }
    }
  } catch {
    Log "ERR region snip: $($_.Exception.Message)"
  }
}

# ---- Lightweight Reminder & Pomodoro Engine (/remind & /pomodoro) ----
$script:reminders = New-Object System.Collections.ArrayList

function Add-PetReminder([int]$seconds, [string]$label, [string]$icon = '⏰') {
  $due = [DateTime]::UtcNow.AddSeconds([Math]::Max(5, $seconds))
  [void]$script:reminders.Add([pscustomobject]@{ dueAt = $due; label = $label; icon = $icon })
  $dispDur = if ($seconds -ge 3600) { "$([math]::Round($seconds / 3600.0, 1)) 小时" } elseif ($seconds -ge 60) { "$([math]::Round($seconds / 60.0, 1)) 分钟" } else { "${seconds} 秒" }
  $ack = "$icon 已设定 $dispDur 后提醒：$label"
  Add-History 'claude' $ack $true
  if ($script:panelMode -eq 'watch') { Show-LiveBubble $ack }
  Update-StatDisplays
  Log "reminder set: +${seconds}s $label"
}

function Handle-LocalReminderCmd([string]$t) {
  if ($t -match '^/pomodoro(?:\s+(\d+))?\s*$') {
    $mins = if ($Matches[1]) { [Math]::Max(1, [Math]::Min(180, [int]$Matches[1])) } else { 25 }
    Add-PetReminder ($mins * 60) "${mins} 分钟专注番茄钟完成，起来活动休息 5 分钟吧" '🍅'
    return $true
  }
  if ($t -match '^/remind\s+(list|ls)\s*$') {
    if ($script:reminders.Count -eq 0) { Add-History 'claude' '当前没有进行中的提醒或番茄钟。' $true }
    else {
      $lines = @()
      foreach ($r in ($script:reminders | Sort-Object dueAt)) {
        $sec = [Math]::Max(0, [int](($r.dueAt - [DateTime]::UtcNow).TotalSeconds))
        $lines += "$($r.icon) 剩 $([int][math]::Floor($sec/60))分$($sec%60)秒 · $($r.label)"
      }
      Add-History 'claude' ($lines -join '；') $true
    }
    return $true
  }
  if ($t -match '^/remind\s+(clear|cancel|stop)\s*$') {
    $script:reminders.Clear(); Update-StatDisplays
    Add-History 'claude' '已清空全部待触发提醒。' $true
    return $true
  }
  if ($t -match '^/remind\s+(\d+)\s*(s|sec|秒|m|min|分|分钟|h|hr|小时)\s*(.*)$') {
    $num = [int]$Matches[1]; $unit = $Matches[2].ToLowerInvariant(); $msg = $Matches[3].Trim()
    if (-not $msg) { $msg = '时间到了' }
    $sec = switch -Regex ($unit) {
      '^(h|hr|小时)$' { $num * 3600 }
      '^(m|min|分|分钟)$' { $num * 60 }
      default { $num }
    }
    Add-PetReminder $sec $msg '⏰'
    return $true
  }
  if ($t -match '^/remind\s*$') {
    Add-History 'claude' '用法：/remind 10m 记得喝水，或 /pomodoro 启动 25 分钟番茄钟，/remind list 查看，/remind clear 清空。' $true
    return $true
  }
  return $false
}

function Check-RemindersDue {
  if ($script:reminders.Count -eq 0) { return }
  $now = [DateTime]::UtcNow
  for ($i = $script:reminders.Count - 1; $i -ge 0; $i--) {
    if ($now -ge $script:reminders[$i].dueAt) {
      $r = $script:reminders[$i]
      $script:reminders.RemoveAt($i)
      $msg = "$($r.icon) 提醒时间到：$($r.label)"
      Bring-PetToFront $false
      Trigger-PetAnim 'super_jump' 1.15
      Spawn-Particle $r.icon '#FFD966' ($script:spriteBaseX + 46) 44 -8 -36 16 1.3
      Spawn-Particle '✨' '#FF9EC4' ($script:spriteBaseX + 70) 48 12 -32 14 1.2
      Deliver-ClaudeReply $msg
      if ($script:cfg.ttsEnabled) { Send-VoiceCmd "tts_test|$msg" }
      Update-StatDisplays
    }
  }
}

function Send-Chat {
  Hide-SlashPopup
  $t = $script:inputBox.Text.Trim()
  $hasAtt = ($script:pendingAttachKind.Length -gt 0 -and $script:pendingAttachPath.Length -gt 0)
  if ($t.Length -eq 0 -and (-not $hasAtt)) { return }
  Remove-Item $script:TypingFile -Force -ErrorAction SilentlyContinue
  $script:inputBox.Text = ''
  $script:lastActivity = [DateTime]::UtcNow

  if (-not $hasAtt) {
    if ($t -ieq '/resume') { Set-PanelMode 'sessions'; return }
    if ($t -ieq '/agents') { Set-PanelMode 'agents';   return }
    if (Handle-LocalReminderCmd $t) { return }
  }

  $wireMsg = $t
  $dispMsg = $t
  if ($hasAtt) {
    $ak = $script:pendingAttachKind; $ap = $script:pendingAttachPath; $al = $script:pendingAttachLabel
    Clear-PendingAttachment
    $promptPart = if ($t.Length -gt 0) { $t } else { '' }
    $wireMsg = "[${ak}:${ap}] $promptPart"
    $dispMsg = if ($t.Length -gt 0) { "[📎 $al] $t" } else { "[📎 $al]" }
  }

  $oneLineWire = ($wireMsg -replace "`r?`n", ' ')
  try { [IO.File]::AppendAllText($script:InboxFile, $oneLineWire + "`r`n", $script:utf8NoBom) } catch {}
  Add-History 'me' $dispMsg $true
  Add-PetStats 5 0
  if ($script:cfg.showReasoning -and (-not $t.StartsWith('/clear'))) {
    $script:statusText = '💭 思考中…'
    Update-InlineThinking
  }
  Trigger-PetAnim 'thinking' 22.0
  Spawn-Particle '✦' '#FFD966' ($script:spriteBaseX + 52) 48 6 -28 13 0.9
  Log "send: $dispMsg"
}

function Pick-Farewell {
  $cnt = $script:farewells.Count; $lastIdx = [int]$script:petState.lastFarewellIdx
  $idx = Get-Random -Minimum 0 -Maximum $cnt
  if ($idx -eq $lastIdx) { $idx = ($idx + 1 + (Get-Random -Minimum 0 -Maximum ($cnt - 1))) % $cnt }
  $script:petState.lastFarewellIdx = $idx; Save-PetState
  return $script:farewells[$idx]
}

function Complete-Shutdown {
  Save-PetState
  Hide-ContextMenu
  Hide-SettingsAcrylic
  Hide-AcrylicBackdrops
  try { $script:winAcrylic1.Close() } catch {}
  try { $script:winAcrylic2.Close() } catch {}
  try { $script:winAcrylicSet.Close() } catch {}
  try { $script:winSettings.Close() } catch {}
  Remove-Item $script:PauseFile  -Force -ErrorAction SilentlyContinue
  Remove-Item $script:TypingFile -Force -ErrorAction SilentlyContinue
  Send-VoiceCmd 'stop'
  try { [IO.File]::AppendAllText($script:InboxFile, "[STOP]`r`n", $script:utf8NoBom) } catch {}
  try {
    if ($script:petHwnd -ne [IntPtr]::Zero) {
      [Win32Pet]::UnregisterHotKey($script:petHwnd, 1) | Out-Null
      [Win32Pet]::UnregisterHotKey($script:petHwnd, 2) | Out-Null
      [Win32Pet]::UnregisterHotKey($script:petHwnd, 3) | Out-Null
    }
  } catch {}
  Dispose-TrayIcon
  $meta = Get-BackendMeta
  if ($null -ne $meta -and $null -ne $meta.pid) {
    try { Start-Process cmd.exe -WindowStyle Hidden -ArgumentList @('/c', "timeout /t 2 /nobreak >nul & taskkill /PID $([int]$meta.pid) /T /F >nul 2>&1") } catch {}
  }
  Log 'quit completed'
  $script:app.Shutdown()
}

function Stop-And-Quit {
  if ($script:isExiting) { return }
  $script:isExiting = $true
  Hide-ContextMenu
  Remove-Item $script:PauseFile -Force -ErrorAction SilentlyContinue
  try { [IO.File]::AppendAllText($script:InboxFile, "[STOP]`r`n", $script:utf8NoBom) } catch {}
  if ($script:isHidden) { Complete-Shutdown; return }
  $bye = Pick-Farewell
  $script:panelMode = 'watch'
  Collapse-AllPanels
  $script:liveStatusCard.Visibility = 'Collapsed'; $script:hoverStatPill.Visibility = 'Collapsed'
  Show-LiveBubble $bye
  Trigger-PetAnim 'exit' 1.55
  Log "farewell exit: $bye"
}

# ---- QQ-Pet Rich Animation Engine State ----
$script:anim          = 'idle'
$script:animStart     = [DateTime]::UtcNow
$script:animEnd       = [DateTime]::MaxValue
$script:nextActionAt  = [DateTime]::UtcNow.AddSeconds(3.5)
$script:nextBlinkAt   = [DateTime]::UtcNow.AddSeconds(2.2)
$script:blinkUntil    = [DateTime]::MinValue
$script:doubleBlink   = $false
$script:nextZzzAt     = [DateTime]::MinValue
$script:walkStartX    = 0.0; $script:walkStartY  = 0.0
$script:walkTargetX   = 0.0; $script:walkTargetY = 0.0
$script:walkDur       = 2.0; $script:walkDir     = 1; $script:walkDirY = 0
$script:nextBubbleAt  = [DateTime]::MinValue
$script:nextOutfitFxAt = [DateTime]::MinValue
$script:nextAmbientFxAt = [DateTime]::UtcNow.AddSeconds(4)
$script:lastOnlineTick = [DateTime]::UtcNow
$script:lastOnlineSaveAt = [DateTime]::UtcNow
$script:lastBalanceMinShown = -1
$script:homeX         = 0.0; $script:homeY       = 0.0
$script:mouseDown     = $false; $script:isDragging = $false
$script:dragStartCur  = New-Object System.Windows.Point(0, 0)
$script:dragStartPetX = 0.0; $script:dragStartPetY = 0.0
$script:lastDragCurX  = 0.0; $script:lastDragCurY  = 0.0
$script:dragVelY      = 0.0; $script:dragTilt      = 0.0; $script:dragTiltVel = 0.0
$script:fallVy        = 0.0; $script:fallTargetY   = 0.0
$script:lastPatStyle  = -1

function Get-NextActionDelay {
  switch ([string]$script:cfg.petActivity) {
    'quiet'  { return 99999 }
    'lively' { return (Get-Random -Minimum 3 -Maximum 7) }
    default  { return (Get-Random -Minimum 8 -Maximum 16) }
  }
}

function Hide-Props {
  $script:propBall.Visibility = 'Collapsed'; $script:propButterfly.Visibility = 'Collapsed'; $script:propFood.Visibility = 'Collapsed'
}
function Trigger-PetAnim([string]$state, [double]$durationSec = 1.5) {
  $now = [DateTime]::UtcNow; $script:anim = $state; $script:animStart = $now; $script:animEnd = $now.AddSeconds($durationSec)
  $script:thinkDots.Visibility = if ($state -eq 'thinking') { 'Visible' } else { 'Collapsed' }
  $eatAnims = @('eat', 'eat_sweet', 'eat_drink', 'eat_spicy', 'eat_coffee', 'eat_cold', 'eat_warm', 'eat_bounce', 'eat_feast')
  if ($state -notin (@('talk', 'drag', 'fall', 'exit', 'blow_bubble') + $eatAnims)) { Set-MouthMode 'none' }
  if ($state -notin @('happy', 'shy_blush', 'eat', 'eat_sweet', 'eat_warm', 'eat_feast', 'dress_up', 'music_groove', 'outfit_neko')) { $script:blushL.Opacity = 0; $script:blushR.Opacity = 0 }
  if ($state -notin (@('play_ball', 'play_butterfly') + $eatAnims)) { Hide-Props }
  if ($state -eq 'play_ball')      { $script:propBall.Visibility = 'Visible' }
  if ($state -eq 'play_butterfly') { $script:propButterfly.Visibility = 'Visible' }
  if ($state -eq 'blow_bubble')    { $script:nextBubbleAt = $now.AddMilliseconds(220) }
  if ($state.StartsWith('outfit_')) { $script:nextOutfitFxAt = $now.AddMilliseconds(180) }
}
function Reset-SpritePose {
  $script:sprite.Opacity = 1.0
  $script:spriteScale.ScaleX = 1; $script:spriteScale.ScaleY = 1; $script:spriteRot.Angle = 0
  $script:spriteMove.X = 0; $script:spriteMove.Y = 0
  $script:shadowScale.ScaleX = 1; $script:shadowScale.ScaleY = 1; $script:groundShadow.Opacity = 1
  for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].X = 0; $script:legT[$i].Y = 0 }
  Hide-Props
}
function Trigger-RandomPatInteraction {
  Add-PetStats 4 0
  $pick = Get-Random -Minimum 0 -Maximum 7
  if ($pick -eq $script:lastPatStyle) { $pick = ($pick + 1) % 7 }
  $script:lastPatStyle = $pick
  switch ($pick) {
    0 { Trigger-PetAnim 'happy' 1.15; Spawn-Particle '♥' '#FF7A9C' ($script:spriteBaseX + 46) 52 -8 -34 15 1.1; Spawn-Particle '✦' '#FFD966' ($script:spriteBaseX + 68) 58 12 -28 12 0.95 }
    1 { Trigger-PetAnim 'spin_joy' 0.95; Spawn-Particle '★' '#FFD966' ($script:spriteBaseX + 26) 50 -14 -32 14 1.0; Spawn-Particle '✦' '#FF9EC4' ($script:spriteBaseX + 74) 50 14 -32 14 1.0 }
    2 { Trigger-PetAnim 'shy_blush' 1.25; Spawn-Particle '♡' '#FF8FA8' ($script:spriteBaseX + 52) 48 4 -24 14 1.1 }
    3 { Trigger-PetAnim 'super_jump' 0.95; Spawn-Particle '✨' '#FFD966' ($script:spriteBaseX + 28) 54 -16 -36 13 1.0; Spawn-Particle '♥' '#FF7A9C' ($script:spriteBaseX + 70) 54 16 -36 13 1.0 }
    4 { Trigger-PetAnim 'music_groove' 1.5; Spawn-Particle '♪' '#7FE3FF' ($script:spriteBaseX + 26) 52 -10 -30 15 1.2; Spawn-Particle '♫' '#FFB088' ($script:spriteBaseX + 74) 48 12 -34 15 1.25 }
    5 { Trigger-PetAnim 'blow_bubble' 2.4 }
    default { Trigger-PetAnim 'curious_wink' 1.05; Spawn-Particle '✨' '#FFD966' ($script:spriteBaseX + 68) 46 10 -26 14 1.0 }
  }
}
function Start-NaturalStroll {
  if ($script:dockSide -ne '') { return }
  $area = [System.Windows.SystemParameters]::WorkArea
  $minX = $area.Left - $script:spriteBaseX + 12; $maxX = $area.Right - ($script:spriteBaseX + $script:spriteW) - 12
  $minY = $area.Top - $script:spriteBaseY + 14;  $maxY = $area.Bottom - ($script:spriteBaseY + $script:spriteH) - 14
  # 4-directional stroll: horizontal (left/right), vertical (up/down), or diagonal!
  $axis = Get-Random -Minimum 0 -Maximum 3
  if ($axis -eq 0) {
    $dx = Get-Random -Minimum -155 -Maximum 156
    if ([Math]::Abs($dx) -lt 52) { $dx = if ($dx -ge 0) { 74 } else { -74 } }
    $dy = Get-Random -Minimum -24 -Maximum 25
  } elseif ($axis -eq 1) {
    $dx = Get-Random -Minimum -26 -Maximum 27
    $dy = Get-Random -Minimum -125 -Maximum 126
    if ([Math]::Abs($dy) -lt 48) { $dy = if ($dy -ge 0) { 68 } else { -68 } }
  } else {
    $dx = Get-Random -Minimum -125 -Maximum 126
    if ([Math]::Abs($dx) -lt 42) { $dx = if ($dx -ge 0) { 60 } else { -60 } }
    $dy = Get-Random -Minimum -105 -Maximum 106
    if ([Math]::Abs($dy) -lt 38) { $dy = if ($dy -ge 0) { 54 } else { -54 } }
  }
  $tx = $script:petX + $dx
  if ([Math]::Abs($tx - $script:homeX) -gt 260) { $tx = $script:homeX + (Get-Random -Minimum -150 -Maximum 151) }
  $tx = [Math]::Max($minX, [Math]::Min($maxX, $tx))
  $ty = $script:petY + $dy
  if ([Math]::Abs($ty - $script:homeY) -gt 180) { $ty = $script:homeY + (Get-Random -Minimum -100 -Maximum 101) }
  $ty = [Math]::Max($minY, [Math]::Min($maxY, $ty))
  $dist = [Math]::Sqrt(($tx - $script:petX) * ($tx - $script:petX) + ($ty - $script:petY) * ($ty - $script:petY))
  if ($dist -lt 30) { Trigger-PetAnim 'look_around' 2.1; return }
  $script:walkStartX = $script:petX; $script:walkStartY = $script:petY; $script:walkTargetX = $tx; $script:walkTargetY = $ty
  $script:walkDir  = if ([Math]::Abs($tx - $script:petX) -lt 18) { 0 } elseif ($tx -ge $script:petX) { 1 } else { -1 }
  $script:walkDirY = if ([Math]::Abs($ty - $script:petY) -lt 18) { 0 } elseif ($ty -ge $script:petY) { 1 } else { -1 }
  $script:walkDur  = [Math]::Max(1.0, $dist / (Get-Random -Minimum 48 -Maximum 78))
  Trigger-PetAnim 'stroll' $script:walkDur
}

# ---- Window Lifecycle & Hotkeys (capture masking handled by capture.ps1 so GameViewer/RDP stays 100% visible!) ----
$script:useWdaStealth = ($null -ne $script:cfg.captureStealth -and [bool]$script:cfg.captureStealth -and (-not $script:allowCapture))
$script:winPet.Add_SourceInitialized({
  try {
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($script:winPet)).Handle
    $script:petHwnd = $h
    $ex = [Win32Pet]::GetWindowLong($h, -20); [Win32Pet]::SetWindowLong($h, -20, $ex -bor 0x80 -bor 0x80000) | Out-Null
    $wda = $false; if ($script:useWdaStealth) { $wda = [Win32Pet]::SetWindowDisplayAffinity($h, 0x11) }
    $src = [System.Windows.Interop.HwndSource]::FromHwnd($h)
    $script:hook = [System.Windows.Interop.HwndSourceHook]{
      param([IntPtr]$hwnd, [int]$msg, [IntPtr]$wParam, [IntPtr]$lParam, [ref]$handled)
      try {
        if ($msg -eq 0x0312) {
          $id = $wParam.ToInt32()
          if ($id -eq 1) {
            if ($script:isHidden) { Bring-PetToFront $false; Set-PanelMode 'chat' }
            elseif ($script:clickThrough) { Bring-PetToFront $false; Set-PanelMode 'chat' }
            elseif ($script:panelMode -ne 'watch') { Set-PanelMode 'watch' }
            else { Bring-PetToFront $false; Set-PanelMode 'chat' }
            $handled.Value = $true
          } elseif ($id -eq 2) { Stop-And-Quit; $handled.Value = $true }
          elseif ($id -eq 3) { Start-RegionSnip; $handled.Value = $true }
        }
      } catch {}
      return [IntPtr]::Zero
    }
    $src.AddHook($script:hook)
    $r1 = [Win32Pet]::RegisterHotKey($h, 1, 0x3 -bor 0x4000, 0x4C)
    $r2 = [Win32Pet]::RegisterHotKey($h, 2, 0x3 -bor 0x4000, 0x51)
    $r3 = [Win32Pet]::RegisterHotKey($h, 3, 0x3 -bor 0x4000, 0x53)
    Log "pet source init hwnd=$h hotkeys=$r1/$r2/$r3 wda=$wda"
    Apply-Passthrough-Style $script:petHwnd $script:clickThrough
  } catch {}
})
$script:winBubble.Add_SourceInitialized({
  try {
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($script:winBubble)).Handle
    $script:bubHwnd = $h
    $ex = [Win32Pet]::GetWindowLong($h, -20); [Win32Pet]::SetWindowLong($h, -20, $ex -bor 0x80 -bor 0x80000) | Out-Null
    $wda = $false; if ($script:useWdaStealth) { $wda = [Win32Pet]::SetWindowDisplayAffinity($h, 0x11) }
    Apply-Passthrough-Style $script:bubHwnd $script:clickThrough
    Log "bubble source init hwnd=$h wda=$wda"
  } catch {}
})
$script:winMenu.Add_SourceInitialized({
  try {
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($script:winMenu)).Handle
    $script:menuHwnd = $h
    $ex = [Win32Pet]::GetWindowLong($h, -20); [Win32Pet]::SetWindowLong($h, -20, $ex -bor 0x80 -bor 0x80000) | Out-Null
    if ($script:useWdaStealth) { [void][Win32Pet]::SetWindowDisplayAffinity($h, 0x11) }
  } catch {}
})
$script:winMenu.Add_Deactivated({ Hide-ContextMenu })
$script:winMenu.Add_KeyDown({ param($s, $e); if ($e.Key -eq [System.Windows.Input.Key]::Escape) { Hide-ContextMenu } })

$script:winSettings.Add_SourceInitialized({
  try {
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($script:winSettings)).Handle
    $script:setHwnd = $h
    $ex = [Win32Pet]::GetWindowLong($h, -20); [Win32Pet]::SetWindowLong($h, -20, $ex -bor 0x80 -bor 0x80000) | Out-Null
    if ($script:useWdaStealth) { [void][Win32Pet]::SetWindowDisplayAffinity($h, 0x11) }
  } catch {}
})
$script:winSettings.Add_LocationChanged({ try { Sync-SettingsAcrylic } catch {} })
$script:winSettings.Add_SizeChanged({     try { Sync-SettingsAcrylic } catch {} })
$script:winSettings.Add_KeyDown({ param($s, $e); if ($e.Key -eq [System.Windows.Input.Key]::Escape) { $e.Handled = $true; Hide-SettingsWindow } })
$script:setDragTop.Add_MouseLeftButtonDown({  param($s, $e); try { if ($e.LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed) { $script:winSettings.DragMove(); Sync-SettingsAcrylic } } catch {} })
$script:setDragLeft.Add_MouseLeftButtonDown({ param($s, $e); try { if ($e.LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed) { $script:winSettings.DragMove(); Sync-SettingsAcrylic } } catch {} })
$script:setScroll.Add_PreviewMouseWheel({     param($s, $e); try { $script:setScroll.ScrollToVerticalOffset($script:setScroll.VerticalOffset - ($e.Delta * 0.45)); $e.Handled = $true } catch {} })

$script:winBubble.Add_SizeChanged({ try { Update-BubblePos } catch {} })
$script:winBubble.Add_KeyDown({ param($s, $e); if ($e.Key -eq [System.Windows.Input.Key]::Escape) { $e.Handled = $true; Set-PanelMode 'watch' } })
$script:padCurrent.Add_SizeChanged({  try { Refresh-ComicPath $script:pathCurrent  $script:padCurrent  $script:currentTailSide ([string]$script:cfg.style -eq 'lyrics') } catch {} })
$script:padOutgoing.Add_SizeChanged({ try { Refresh-ComicPath $script:pathOutgoing $script:padOutgoing $script:outTailSide     ([string]$script:cfg.style -eq 'lyrics') } catch {} })

$script:winPet.Add_Loaded({
  try {
    $script:telemetry = Read-TelemetryObj
    Init-TrayIcon; Apply-Look
    if ($null -eq $script:cfg.petX -or $null -eq $script:cfg.petY) { Set-DefaultPetPos }
    else { $script:petX = [double]$script:cfg.petX; $script:petY = [double]$script:cfg.petY; Clamp-Pet; $script:homeX = $script:petX; $script:homeY = $script:petY }
    Update-PetPos
    Trigger-PetAnim 'enter' 0.92
    if ($ShowSettings)     {
      $initTab = if ($ShowVoiceTab) { 'voice' } elseif ($ShowAgentTab) { 'agent' } elseif ($ShowAboutTab) { 'about' } else { 'look' }
      Show-SettingsWindow $initTab
    }
    elseif ($ShowAgents)   { Set-PanelMode 'agents' }
    elseif ($ShowTools)    { Set-PanelMode 'tools' }
    elseif ($ShowSessions) { Set-PanelMode 'sessions' }
    elseif ($ShowWardrobe) { Set-PanelMode 'wardrobe' }
    elseif ($ShowFeed)     { Set-PanelMode 'feed' }
    elseif ($Unlocked)     { Set-PanelMode 'chat' }
    Log 'loaded'
  } catch { Log "ERR loaded: $($_.Exception.Message)" }
})

# ---- Pet Interactions ----
$script:petHit.Add_MouseEnter({
  $script:petHovered = $true
  $script:dockLeaveAt = [DateTime]::MaxValue
  Update-StatDisplays
})
$script:petHit.Add_MouseLeave({
  $script:petHovered = $false
  if ($script:dockSide -ne '') { $script:dockLeaveAt = [DateTime]::UtcNow.AddMilliseconds(650) }
  Update-StatDisplays
})

$script:petHit.Add_MouseLeftButtonDown({
  param($s, $e)
  try {
    if ($script:clickThrough -or $script:isHidden) { return }
    $e.Handled = $true; Hide-ContextMenu; $script:lastActivity = [DateTime]::UtcNow
    if ($e.ClickCount -ge 2) {
      $script:mouseDown = $false; $script:isDragging = $false
      if ($script:petHit.IsMouseCaptured) { $script:petHit.ReleaseMouseCapture() }
      if ($script:panelMode -eq 'chat') { Set-PanelMode 'watch' } else { Set-PanelMode 'chat' }
      return
    }
    $cur = Get-CursorDip
    $script:mouseDown = $true; $script:isDragging = $false
    $script:dragStartCur = $cur; $script:lastDragCurX = $cur.X; $script:lastDragCurY = $cur.Y
    $script:dragStartPetX = $script:petX; $script:dragStartPetY = $script:petY
    $script:dragTilt = 0.0; $script:dragTiltVel = 0.0; $script:dragVelY = 0.0
    [void]$script:petHit.CaptureMouse()
  } catch {}
})
$script:petHit.Add_MouseMove({
  param($s, $e)
  try {
    if (-not $script:mouseDown) { return }
    $cur = Get-CursorDip; $dx = $cur.X - $script:dragStartCur.X; $dy = $cur.Y - $script:dragStartCur.Y
    if ((-not $script:isDragging) -and ([Math]::Sqrt($dx * $dx + $dy * $dy) -gt 4.0)) {
      $script:isDragging = $true; $script:hoverStatPill.Visibility = 'Collapsed'; Trigger-PetAnim 'drag' 999.0; $script:lastActivity = [DateTime]::UtcNow
    }
    if ($script:isDragging) {
      $stepVx = $cur.X - $script:lastDragCurX; $stepVy = $cur.Y - $script:lastDragCurY
      $script:lastDragCurX = $cur.X; $script:lastDragCurY = $cur.Y
      $script:dragVelY = $script:dragVelY * 0.5 + $stepVy * 0.5
      $targetTilt = [Math]::Max(-26.0, [Math]::Min(26.0, -$stepVx * 1.65))
      $script:dragTiltVel = $script:dragTiltVel * 0.55 + ($targetTilt - $script:dragTilt) * 0.45
      $script:petX = $script:dragStartPetX + $dx; $script:petY = $script:dragStartPetY + $dy
      Clamp-Pet; Update-PetPos; Update-BubblePos
    }
  } catch {}
})
$script:petHit.Add_MouseLeftButtonUp({
  param($s, $e)
  try {
    if (-not $script:mouseDown) { return }
    $e.Handled = $true; $script:mouseDown = $false
    if ($script:petHit.IsMouseCaptured) { $script:petHit.ReleaseMouseCapture() }
    $script:lastActivity = [DateTime]::UtcNow
    if ($script:isDragging) {
      $script:isDragging = $false
      $area = [System.Windows.SystemParameters]::WorkArea
      $highDrop = ($script:petY -lt ($area.Top + 115)) -or ($script:dragVelY -gt 5.5)
      $floorY = $area.Bottom - ($script:spriteBaseY + $script:spriteH) - 180
      if ($highDrop -and $script:petY -lt ($floorY - 70)) {
        $script:fallVy = [Math]::Max(80.0, $script:dragVelY * 26.0); $script:fallTargetY = $floorY; Trigger-PetAnim 'fall' 5.0
      } else {
        $script:homeX = $script:petX; $script:homeY = $script:petY
        $petLeftNow  = $script:petX + $script:spriteBaseX
        $petRightNow = $petLeftNow + $script:spriteW
        if ($petLeftNow -le ($area.Left + 22)) {
          $script:dockSide = 'left'
          $script:dockLeaveAt = [DateTime]::UtcNow.AddMilliseconds(900)
          Spawn-Particle '🧲' '#58C4F6' ($script:spriteBaseX + 50) 44 8 -26 13 0.9
        } elseif ($petRightNow -ge ($area.Right - 22)) {
          $script:dockSide = 'right'
          $script:dockLeaveAt = [DateTime]::UtcNow.AddMilliseconds(900)
          Spawn-Particle '🧲' '#58C4F6' ($script:spriteBaseX + 50) 44 -8 -26 13 0.9
        } else {
          $script:dockSide = ''
        }
        $script:cfg.petX = [math]::Round($script:petX); $script:cfg.petY = [math]::Round($script:petY); Save-Cfg
        Trigger-PetAnim 'land' 0.44; Update-BubblePos
      }
    } else { Trigger-RandomPatInteraction }
  } catch {}
})
$script:petHit.Add_MouseRightButtonUp({
  param($s, $e); try { if (-not $script:clickThrough -and (-not $script:isHidden)) { $e.Handled = $true; $script:lastActivity = [DateTime]::UtcNow; Show-ContextMenu } } catch {}
})
$script:petHit.Add_MouseUp({
  param($s, $e); try { if (-not $script:clickThrough -and (-not $script:isHidden) -and $e.ChangedButton -eq [System.Windows.Input.MouseButton]::Middle) { $e.Handled = $true; if ($script:winSettings.IsVisible) { Hide-SettingsWindow } else { Show-SettingsWindow } } } catch {}
})

# ---- Pet Drag & Drop File / Image Direct Ask ----
$script:winPet.Add_PreviewDragEnter({
  param($s, $e)
  try {
    if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
      $e.Effects = [System.Windows.DragDropEffects]::Copy
      $script:dropHintPill.Visibility = 'Visible'
      Set-EyeMode 'wide'
      $e.Handled = $true
    }
  } catch {}
})
$script:winPet.Add_PreviewDragOver({
  param($s, $e)
  try {
    if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
      $e.Effects = [System.Windows.DragDropEffects]::Copy
      $e.Handled = $true
    }
  } catch {}
})
$script:winPet.Add_PreviewDragLeave({
  try { $script:dropHintPill.Visibility = 'Collapsed'; Set-EyeMode 'open' } catch {}
})
$script:winPet.Add_Drop({
  param($s, $e)
  try {
    $script:dropHintPill.Visibility = 'Collapsed'
    if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
      $files = $e.Data.GetData([System.Windows.DataFormats]::FileDrop)
      if ($files -and $files.Length -gt 0) {
        $fPath = [string]$files[0]
        if (Test-Path $fPath -PathType Leaf) {
          $fName = [IO.Path]::GetFileName($fPath)
          Trigger-PetAnim 'happy' 0.9
          Spawn-Particle '📎' '#D77757' ($script:spriteBaseX + 52) 46 6 -28 14 1.0
          Set-PendingAttachment 'ATTACH' $fPath $fName
          Log "file drop: $fPath"
        }
      }
      $e.Handled = $true
    }
  } catch { Log "ERR drop: $($_.Exception.Message)" }
})

# Menu Actions
foreach ($mmb in $script:mnuModeBtns) {
  $mmb.Add_Click({
    param($s, $e)
    try {
      $script:cfg.watchMode = [string]$s.Tag
      Save-Cfg; Apply-Look; Rebuild-TrayMenu; Hide-ContextMenu
      Trigger-PetAnim 'hop' 0.55
    } catch {}
  })
}
$script:mnuReply.Add_Click({    try { Set-PanelMode 'chat' }     catch {} })
$script:mnuSessions.Add_Click({ try { Set-PanelMode 'sessions' } catch {} })
$script:mnuAgents.Add_Click({   try { Set-PanelMode 'agents' }   catch {} })
$script:mnuTools.Add_Click({    try { Set-PanelMode 'tools' }    catch {} })
$script:mnuSnip.Add_Click({     try { Hide-ContextMenu; Start-RegionSnip } catch {} })
$script:mnuFeed.Add_Click({     try { Set-PanelMode 'feed' }     catch {} })
$script:mnuWardrobe.Add_Click({ try { Set-PanelMode 'wardrobe' } catch {} })
$script:mnuSettings.Add_Click({ try { Show-SettingsWindow }      catch {} })
$script:mnuMuteTts.Add_Click({
  try {
    $script:cfg.ttsEnabled = -not [bool]$script:cfg.ttsEnabled
    if (-not $script:cfg.ttsEnabled) { Send-VoiceCmd 'tts_stop' }
    Save-Cfg; Apply-Look; Rebuild-TrayMenu; Hide-ContextMenu
  } catch {}
})
$script:mnuHide.Add_Click({     try { Set-PetHidden $true }      catch {} })
$script:mnuQuit.Add_Click({     try { Stop-And-Quit }            catch {} })

# Comic Bubble Hover, Click, One-Click Copy & Manual 'x' Close
$script:liveHost.Add_MouseEnter({
  $script:bubbleHovered = $true
  try { Start-EaseAnim $script:btnBubbleCopy ([System.Windows.UIElement]::OpacityProperty) $script:btnBubbleCopy.Opacity 0.85 150 'SwiftOut' } catch {}
})
$script:liveHost.Add_MouseLeave({
  $script:bubbleHovered = $false
  try { Start-EaseAnim $script:btnBubbleCopy ([System.Windows.UIElement]::OpacityProperty) $script:btnBubbleCopy.Opacity 0 160 'InOut' } catch {}
  if ($script:shown -and ($script:panelMode -eq 'watch')) { $script:hideAt = [DateTime]::UtcNow.AddMilliseconds([Math]::Max(2500, [double]$script:cfg.holdSec * 500)) }
})
$script:padCurrent.Add_MouseLeftButtonUp({
  param($s, $e); try { if (-not $script:clickThrough -and (-not $script:isHidden)) { $e.Handled = $true; Set-PanelMode 'chat' } } catch {}
})
$script:btnBubbleCopy.Add_Click({
  param($s, $e); try { $e.Handled = $true; Copy-TextWithFeedback $script:currentText $script:bubCopyPath } catch {}
})
$script:btnBubbleClose.Add_Click({
  param($s, $e); try { $e.Handled = $true; Hide-LiveBubbleAnimated } catch {}
})

# Smooth Scroll in Chat Log & Sessions List
$script:logScroll.Add_PreviewMouseWheel({    param($s, $e); try { $script:logScroll.ScrollToVerticalOffset($script:logScroll.VerticalOffset - ($e.Delta * 0.45)); $e.Handled = $true } catch {} })
$script:sessScroll.Add_PreviewMouseWheel({   param($s, $e); try { $script:sessScroll.ScrollToVerticalOffset($script:sessScroll.VerticalOffset - ($e.Delta * 0.45)); $e.Handled = $true } catch {} })
$script:agentsScroll.Add_PreviewMouseWheel({ param($s, $e); try { $script:agentsScroll.ScrollToVerticalOffset($script:agentsScroll.VerticalOffset - ($e.Delta * 0.45)); $e.Handled = $true } catch {} })

# Chat Input (Multiline Shift+Enter, '/' color highlight & autocomplete), Collapse Chevron, Settings, Tools, Sessions, Wardrobe & Feed Wiring
$script:inputBox.Add_TextChanged({
  $hasTxt = ($script:inputBox.Text.Length -gt 0)
  $script:inputPlaceholder.Visibility = if ($hasTxt) { 'Collapsed' } else { 'Visible' }
  Update-InputSlashStyle
  Update-SlashPopup
  if ($hasTxt) {
    $now = [DateTime]::UtcNow
    if (($now - $script:lastTypingTouch).TotalMilliseconds -ge 350) { $script:lastTypingTouch = $now; try { [IO.File]::WriteAllText($script:TypingFile, '1', $script:utf8NoBom) } catch {} }
  } else { Remove-Item $script:TypingFile -Force -ErrorAction SilentlyContinue }
})
$script:inputBox.Add_GotFocus({  $script:inputSurface.BorderBrush = $script:pal.inputFocusRim })
$script:inputBox.Add_LostFocus({ $script:inputSurface.BorderBrush = $script:pal.specularRim })
$script:inputBox.Add_PreviewKeyDown({
  param($s, $e)
  $popupOpen = ($script:slashPopup.Visibility -eq 'Visible' -and $script:slashMatches.Count -gt 0)
  if ($popupOpen) {
    if ($e.Key -eq [System.Windows.Input.Key]::Down) {
      $script:slashSelIdx = ($script:slashSelIdx + 1) % $script:slashMatches.Count
      Highlight-SlashRow; $e.Handled = $true; return
    } elseif ($e.Key -eq [System.Windows.Input.Key]::Up) {
      $script:slashSelIdx = ($script:slashSelIdx - 1 + $script:slashMatches.Count) % $script:slashMatches.Count
      Highlight-SlashRow; $e.Handled = $true; return
    } elseif ($e.Key -eq [System.Windows.Input.Key]::Tab) {
      Apply-SlashSelection $script:slashSelIdx; $e.Handled = $true; return
    } elseif ($e.Key -eq [System.Windows.Input.Key]::Return -and ($script:inputBox.Text -ne $script:slashMatches[$script:slashSelIdx].cmd)) {
      Apply-SlashSelection $script:slashSelIdx; $e.Handled = $true; return
    } elseif ($e.Key -eq [System.Windows.Input.Key]::Escape) {
      Hide-SlashPopup; $e.Handled = $true; return
    }
  }
  if ($e.Key -eq [System.Windows.Input.Key]::Return) {
    $mods = [System.Windows.Input.Keyboard]::Modifiers
    if (($mods -band [System.Windows.Input.ModifierKeys]::Shift) -ne 0) {
      $ci = $script:inputBox.CaretIndex
      $script:inputBox.Text = $script:inputBox.Text.Insert($ci, "`r`n")
      $script:inputBox.CaretIndex = $ci + 2
      $e.Handled = $true
    } else {
      $e.Handled = $true; Send-Chat
    }
  } elseif ($e.Key -eq [System.Windows.Input.Key]::Escape) {
    $e.Handled = $true; Set-PanelMode 'watch'
  }
})
$script:btnAttachClear.Add_Click({    try { Clear-PendingAttachment } catch {} })
$script:btnToolSnip.Add_Click({       try { Start-RegionSnip }        catch {} })
$script:btnToolPomodoro.Add_Click({   try { Set-PanelMode 'watch'; Add-PetReminder (25 * 60) '25 分钟专注番茄钟完成，起来活动休息 5 分钟吧' '🍅' } catch {} })
$script:btnSend.Add_Click({           try { Send-Chat }              catch {} })
$script:btnTermTop.Add_Click({        try { Open-SessionInTerminal } catch {} })
$script:btnTermInline.Add_Click({     try { Open-SessionInTerminal } catch {} })
$script:btnCollapseTop.Add_Click({    try { Set-PanelMode 'watch' }  catch {} })
$script:btnCollapseInline.Add_Click({ try { Set-PanelMode 'watch' }  catch {} })

# Mic Button: supports BOTH Press-and-Hold (>=280ms) AND Tap-to-Toggle (<280ms)!
$script:btnMic.Add_PreviewMouseLeftButtonDown({
  param($s, $e)
  try {
    if (-not $script:cfg.micEnabled) {
      Add-History 'claude' '请先在「设置 → 语音」中开启用户麦克风。' $true
      $e.Handled = $true
      return
    }
    $script:micBtnDownAt = [DateTime]::UtcNow
    if ($script:micToggleLatched -and $script:voiceRecording) {
      $script:micToggleLatched = $false
      Send-VoiceCmd 'mic_stop'
    } else {
      Send-VoiceCmd 'mic_start'
    }
  } catch {}
})
$script:btnMic.Add_PreviewMouseLeftButtonUp({
  param($s, $e)
  try {
    if (-not $script:cfg.micEnabled) { return }
    $heldMs = ([DateTime]::UtcNow - $script:micBtnDownAt).TotalMilliseconds
    if ($heldMs -ge 280) {
      $script:micToggleLatched = $false
      Send-VoiceCmd 'mic_stop'
    } elseif ($script:voiceRecording) {
      # Short tap -> stay recording until next tap
      $script:micToggleLatched = $true
    }
  } catch {}
})
$script:btnPassthrough.Add_Click({       try { Hide-SettingsWindow; Set-Passthrough $true } catch {} })
$script:btnSetToChat.Add_Click({         try { Start-Process $script:RepoUrl }              catch {} })
$script:btnSetClose.Add_Click({          try { Hide-SettingsWindow }                        catch {} })
$script:btnOpenAgentsFromSet.Add_Click({ try { Hide-SettingsWindow; Set-PanelMode 'agents' } catch {} })
$script:btnAgentsOpenSet.Add_Click({     try { Set-PanelMode 'watch'; Show-SettingsWindow 'agent' } catch {} })
$script:btnAgentsClose.Add_Click({       try { Set-PanelMode 'watch' } catch {} })
$script:btnAgentsClearDone.Add_Click({
  try {
    [IO.File]::AppendAllText($script:InboxFile, "/agent clear`r`n", $script:utf8NoBom)
    Start-Sleep -Milliseconds 120
    Populate-AgentsPanel
  } catch {}
})
$script:btnWardClose.Add_Click({         try { Set-PanelMode 'watch' } catch {} })
$script:btnFeedClose.Add_Click({      try { Set-PanelMode 'watch' }  catch {} })
$script:btnToolsClose.Add_Click({     try { Set-PanelMode 'watch' }  catch {} })
$script:btnSessClose.Add_Click({      try { Set-PanelMode 'watch' }  catch {} })
$script:btnNewSession.Add_Click({
  try {
    [IO.File]::AppendAllText($script:InboxFile, "/clear`r`n", $script:utf8NoBom)
    $script:history.Clear()
    Set-PanelMode 'chat'
  } catch {}
})

$script:btnSrcClip.Add_Click({   $script:toolSourceMode = 'clip';   Refresh-ToolSourcePreview })
$script:btnSrcScreen.Add_Click({ $script:toolSourceMode = 'screen'; Refresh-ToolSourcePreview })
foreach ($tb in $script:toolBtns) {
  $tb.Add_Click({ param($s, $e); try { $parts = ([string]$s.Tag) -split '\|'; Run-QuickTool $parts[0] $parts[1] } catch {} })
}

$script:tabLook.Add_Click({  Switch-SettingsTab 'look'  $true })
$script:tabChat.Add_Click({  Switch-SettingsTab 'chat'  $true })
$script:tabVoice.Add_Click({ Switch-SettingsTab 'voice' $true })
$script:tabAgent.Add_Click({ Switch-SettingsTab 'agent' $true })
$script:tabPet.Add_Click({   Switch-SettingsTab 'pet'   $true })
$script:tabAbout.Add_Click({ Switch-SettingsTab 'about' $true })

$script:btnCheckUpdate.Add_Click({    try { Check-GitHubUpdate } catch {} })
$script:btnDownloadUpdate.Add_Click({
  try {
    $u = if ($script:latestReleaseUrl) { $script:latestReleaseUrl } else { "$($script:RepoUrl)/releases" }
    Start-Process $u
  } catch {}
})
$script:btnAboutGitHub.Add_Click({    try { Start-Process $script:RepoUrl } catch {} })

foreach ($ab in $script:activityBtns) {
  $ab.Add_Click({
    param($s, $e)
    try {
      $script:cfg.petActivity = [string]$s.Tag
      Save-Cfg; Apply-Look
      $script:nextActionAt = [DateTime]::UtcNow.AddSeconds((Get-NextActionDelay))
      if ($script:cfg.petActivity -ne 'quiet') { Trigger-PetAnim 'hop' 0.55 }
    } catch {}
  })
}

$script:btnWardPrev.Add_Click({   try { if ($script:wardPage -gt 0) { Render-WardrobePage ($script:wardPage - 1) -1; Update-BubblePos } } catch {} })
$script:btnWardNext.Add_Click({   try { if ($script:wardPage -lt 1) { Render-WardrobePage ($script:wardPage + 1)  1; Update-BubblePos } } catch {} })
$script:btnWardUnlock.Add_Click({ try { Unlock-TryOnOutfit; Update-BubblePos } catch {} })
$script:btnFeedPrev.Add_Click({   try { if ($script:feedPage -gt 0) { Render-FeedPage ($script:feedPage - 1) -1; Update-BubblePos } } catch {} })
$script:btnFeedNext.Add_Click({   try { if ($script:feedPage -lt 1) { Render-FeedPage ($script:feedPage + 1)  1; Update-BubblePos } } catch {} })

# Native Win11 ToggleSwitch Handlers (guarded against programmatic sync)
$script:tglAcrylic.Add_Click({    if ($script:syncingToggles) { return }; try { $script:cfg.acrylic = [bool]$script:tglAcrylic.IsChecked; Save-Cfg; Apply-Look } catch {} })
$script:tglReason.Add_Click({     if ($script:syncingToggles) { return }; try { $script:cfg.showReasoning = [bool]$script:tglReason.IsChecked; Save-Cfg; Apply-Look } catch {} })
$script:tglTelemetry.Add_Click({  if ($script:syncingToggles) { return }; try { $script:cfg.showTelemetry = [bool]$script:tglTelemetry.IsChecked; Save-Cfg; Apply-Look } catch {} })
$script:tglMeetingDnd.Add_Click({ if ($script:syncingToggles) { return }; try { $script:cfg.meetingDnd = [bool]$script:tglMeetingDnd.IsChecked; if (-not $script:cfg.meetingDnd) { Remove-Item $script:DndFile -Force -ErrorAction SilentlyContinue }; Save-Cfg; Apply-Look } catch {} })
$script:tglTts.Add_Click({        if ($script:syncingToggles) { return }; try { $script:cfg.ttsEnabled = [bool]$script:tglTts.IsChecked; if (-not $script:cfg.ttsEnabled) { Send-VoiceCmd 'tts_stop' }; Save-Cfg; Apply-Look; Rebuild-TrayMenu } catch {} })
$script:tglMic.Add_Click({        if ($script:syncingToggles) { return }; try { $script:cfg.micEnabled = [bool]$script:tglMic.IsChecked; if (-not $script:cfg.micEnabled) { Send-VoiceCmd 'mic_stop' }; Save-Cfg; Apply-Look } catch {} })
$script:tglSysAudio.Add_Click({   if ($script:syncingToggles) { return }; try { $script:cfg.sysAudioEnabled = [bool]$script:tglSysAudio.IsChecked; Save-Cfg; Apply-Look } catch {} })
$script:tglMultiAgent.Add_Click({ if ($script:syncingToggles) { return }; try { $script:cfg.multiAgent = [bool]$script:tglMultiAgent.IsChecked; Save-Cfg; Apply-Look } catch {} })
$script:tglStats.Add_Click({      if ($script:syncingToggles) { return }; try { $script:cfg.showStats = [bool]$script:tglStats.IsChecked; Save-Cfg; Apply-Look } catch {} })
$script:tglAutostart.Add_Click({  if ($script:syncingToggles) { return }; try { Set-AutostartEnabled ([bool]$script:tglAutostart.IsChecked); Apply-Look } catch {} })

foreach ($scb in $script:scaleBtns) {
  $scb.Add_Click({
    param($s, $e)
    try {
      $script:cfg.petScale = [double]$s.Tag
      Save-Cfg; Apply-Look; Apply-PetScale $true
      Trigger-PetAnim 'hop' 0.55
    } catch {}
  })
}
foreach ($mab in $script:maxAgentBtns) { $mab.Add_Click({ param($s, $e); try { $script:cfg.maxAgents = [int]$s.Tag; Save-Cfg; Apply-Look } catch {} }) }

$script:btnTtsTest.Add_Click({     try { Send-VoiceCmd 'tts_test|你好，我是 ClaudePet，语音播报已经准备好啦。' } catch {} })
foreach ($vb in $script:voiceBtns) { $vb.Add_Click({ param($s, $e); try { $script:cfg.ttsVoice = [string]$s.Tag; Save-Cfg; Apply-Look; Send-VoiceCmd 'tts_test|你好，当前音色已切换。' } catch {} }) }
foreach ($hb in $script:hkBtns)    { $hb.Add_Click({ param($s, $e); try { $script:cfg.micHotkey = [string]$s.Tag; Save-Cfg; Apply-Look } catch {} }) }

$script:btnThemeAuto.Add_Click({  try { $script:cfg.theme = 'auto';  Save-Cfg; Apply-Look } catch {} })
$script:btnThemeLight.Add_Click({ try { $script:cfg.theme = 'light'; Save-Cfg; Apply-Look } catch {} })
$script:btnThemeDark.Add_Click({  try { $script:cfg.theme = 'dark';  Save-Cfg; Apply-Look } catch {} })
$script:btnFsMinus.Add_Click({    try { $script:cfg.fontSize = [Math]::Max(12, [int]$script:cfg.fontSize - 1); Save-Cfg; Apply-Look } catch {} })
$script:btnFsPlus.Add_Click({     try { $script:cfg.fontSize = [Math]::Min(36, [int]$script:cfg.fontSize + 1); Save-Cfg; Apply-Look } catch {} })
$script:btnHoldMinus.Add_Click({  try { $script:cfg.holdSec  = [Math]::Max(3,  [int]$script:cfg.holdSec - 1);  Save-Cfg; Apply-Look } catch {} })
$script:btnHoldPlus.Add_Click({   try { $script:cfg.holdSec  = [Math]::Min(60, [int]$script:cfg.holdSec + 1);  Save-Cfg; Apply-Look } catch {} })
$script:btnFont.Add_Click({       try { $idx = $script:fonts.IndexOf([string]$script:cfg.fontFamily); $script:cfg.fontFamily = $script:fonts[($idx + 1) % $script:fonts.Count]; Save-Cfg; Apply-Look } catch {} })
foreach ($sw in $script:swatches) { $sw.Add_Click({ param($s, $e); try { $script:cfg.textColor = [string]$s.Tag; Save-Cfg; Apply-Look } catch {} }) }
$script:btnStyleBubble.Add_Click({ try { $script:cfg.style = 'bubble'; Save-Cfg; Apply-Look } catch {} })
$script:btnStyleLyrics.Add_Click({ try { $script:cfg.style = 'lyrics'; Save-Cfg; Apply-Look } catch {} })
$script:btnBalRefresh.Add_Click({  try { Request-BalanceRefresh } catch {} })
$script:btnInBalRefresh.Add_Click({try { Request-BalanceRefresh } catch {} })
foreach ($mb in $script:modeBtns) { $mb.Add_Click({ param($s, $e); try { $script:cfg.watchMode = [string]$s.Tag; Save-Cfg; Apply-Look; Update-BubblePos } catch {} }) }
foreach ($ib in $script:intervalBtns) { $ib.Add_Click({ param($s, $e); try { $script:cfg.intervalSec = [int]$s.Tag; $script:cfg.watchMode = 'interval'; Save-Cfg; Apply-Look } catch {} }) }
$script:btnBackTray.Add_Click({    try { $script:cfg.backendMode = 'tray';   Save-Cfg; Apply-Look; Apply-BackendVisibility } catch {} })
$script:btnBackWindow.Add_Click({  try { $script:cfg.backendMode = 'window'; Save-Cfg; Apply-Look; Apply-BackendVisibility } catch {} })
$script:btnResetPos.Add_Click({    try { $script:dockSide = ''; $script:cfg.petX = $null; $script:cfg.petY = $null; Save-Cfg; Set-DefaultPetPos; Update-PetPos; Update-BubblePos; Trigger-PetAnim 'hop' 0.65 } catch {} })
$script:btnTestBubble.Add_Click({
  try {
    $msg = $script:previewSamples[$script:previewIdx % $script:previewSamples.Count]; $script:previewIdx++
    $script:panelMode = 'watch'; Collapse-AllPanels
    Deliver-ClaudeReply $msg
  } catch {}
})

# ---- Poll Timer: Online-Time Currency, Bubble, Inline Reasoning, UI Commands, Theme & Decay (180ms) ----
$script:poll = New-Object System.Windows.Threading.DispatcherTimer
$script:poll.Interval = [TimeSpan]::FromMilliseconds(180)
$script:poll.Add_Tick({
  try {
    $now = [DateTime]::UtcNow
    # Continuous online-time currency accumulation (1 online minute = +1 时光分)
    $deltaSec = ($now - $script:lastOnlineTick).TotalSeconds
    $script:lastOnlineTick = $now
    if ($deltaSec -gt 0 -and $deltaSec -lt 5.0 -and (-not $script:isHidden)) {
      $script:petState.totalOnlineSec = [double]$script:petState.totalOnlineSec + $deltaSec
      $script:petState.timeBalanceSec = [double]$script:petState.timeBalanceSec + $deltaSec
      $curBalMin = Get-TimeBalanceMin
      if ($curBalMin -ne $script:lastBalanceMinShown) {
        $script:lastBalanceMinShown = $curBalMin
        Update-StatDisplays
        if ($script:panelMode -eq 'wardrobe') { Render-WardrobePage $script:wardPage 0 }
        elseif ($script:panelMode -eq 'feed') { Render-FeedPage $script:feedPage 0 }
      } elseif ($script:winSettings.IsVisible -and $script:activeSetTab -eq 'about' -and (($now - $script:lastOnlineSaveAt).TotalSeconds -ge 4.0)) {
        Update-EconomyDisplays
      }
      if (($now - $script:lastOnlineSaveAt).TotalSeconds -ge 20.0) {
        $script:lastOnlineSaveAt = $now
        Save-PetState
      }
    }
    if ([string]$script:cfg.theme -eq 'auto' -and ($now - $script:lastThemePoll).TotalSeconds -ge 2.5) {
      $script:lastThemePoll = $now
      if ((Get-SystemIsLight) -ne $script:isLightNow) { Apply-Look }
    }
    if (($now - $script:lastDecayAt).TotalSeconds -ge 60) {
      $script:lastDecayAt = $now
      if (-not $script:isHidden) {
        $script:petState.hunger = [Math]::Max(0.0, $script:petState.hunger - 0.25)
        $mDrop = if ($script:petState.hunger -lt 20) { 0.4 } else { 0.16 }
        $script:petState.mood = [Math]::Max(0.0, $script:petState.mood - $mDrop)
        Save-PetState; Update-StatDisplays
      }
    }

    if (-not $script:isHidden) {
      Check-RemindersDue
      # Backend -> UI sync commands (/clear, /resume)
      if (Test-Path $script:UiCmdFile) {
        $ui = Get-Item $script:UiCmdFile -ErrorAction Stop
        $umt = $ui.LastWriteTimeUtc.Ticks
        if ($umt -ne $script:lastUiCmdMtime) {
          $uraw = Read-TextShared $script:UiCmdFile
          if ($null -ne $uraw) {
            $script:lastUiCmdMtime = $umt
            $uParts = $uraw.Trim() -split '\|'
            if ($uParts.Count -ge 2) {
              if ($uParts[1] -eq 'clear_history') { $script:history.Clear(); Render-Log $true $false; Update-BubblePos }
              elseif ($uParts[1] -eq 'quit') { Stop-And-Quit }
              elseif ($uParts[1] -eq 'open_sessions') { Set-PanelMode 'sessions' }
              elseif ($uParts[1] -eq 'open_agents') { Set-PanelMode 'agents' }
              elseif ($uParts[1] -eq 'refresh_agents') { Populate-AgentsPanel; Update-StatDisplays }
              elseif ($uParts[1] -eq 'load_session' -and $uParts.Count -ge 3) { Load-SessionHistory $uParts[2]; if ($script:panelMode -ne 'chat') { Set-PanelMode 'chat' } }
            }
          }
        }
      }

      # Poll telemetry.json (context % + API balance) on file change
      if (Test-Path $script:TelemetryFile) {
        try {
          $ti = Get-Item $script:TelemetryFile -ErrorAction Stop
          $tmt = $ti.LastWriteTimeUtc.Ticks
          if ($tmt -ne $script:lastTelMtime) {
            $script:lastTelMtime = $tmt
            $tObj = Read-TelemetryObj
            if ($null -ne $tObj) {
              $script:telemetry = $tObj
              Update-TelemetryDisplays
              if ($script:panelMode -eq 'chat') { Update-BubblePos }
            }
          }
        } catch {}
      }

      # Poll agents.json (~1.2s) for live multi-agent badge & task manager sync
      if (($now - $script:lastAgentsPoll).TotalSeconds -ge 1.2) {
        $script:lastAgentsPoll = $now
        if (Test-Path $script:AgentsFile) {
          try {
            $ai = Get-Item $script:AgentsFile -ErrorAction Stop
            $amt = $ai.LastWriteTimeUtc.Ticks
            if ($amt -ne $script:lastAgentsMtime -or ($script:panelMode -eq 'agents' -and $script:runningAgentCount -gt 0)) {
              $script:lastAgentsMtime = $amt
              $agArr = Read-AgentsList
              $rc = 0; foreach ($agIt in $agArr) { if ([string]$agIt.status -eq 'running') { $rc++ } }
              $prevRc = $script:runningAgentCount
              $script:runningAgentCount = $rc
              if ($script:panelMode -eq 'agents') { Populate-AgentsPanel; Update-BubblePos }
              if ($rc -ne $prevRc -or $rc -gt 0) { Update-StatDisplays }
            }
          } catch {}
        }
      }

      # Poll voice_state.txt (Mic Push-to-Talk & Button recording/transcription feedback)
      if (Test-Path $script:VoiceStateFile) {
        $vi = Get-Item $script:VoiceStateFile -ErrorAction Stop
        $vmt = $vi.LastWriteTimeUtc.Ticks
        if ($vmt -ne $script:lastVoiceStateTick) {
          $vraw = Read-TextShared $script:VoiceStateFile
          if ($null -ne $vraw) {
            $script:lastVoiceStateTick = $vmt
            $vParts = $vraw.Trim() -split '\|', 2
            $vKind = $vParts[0]
            if ($vKind -eq 'recording') {
              $script:voiceRecording = $true
              $script:micPath.Stroke = Br '#E04848'
              $script:statusText = if ($vParts.Count -ge 2 -and $vParts[1] -eq 'key') { '🎙 正在聆听…（松开发送）' } else { '🎙 正在聆听…（松开或再点发送）' }
              Update-InlineThinking
              Trigger-PetAnim 'curious_wink' 15.0
            } elseif ($vKind -eq 'recognizing') {
              $script:voiceRecording = $false; $script:micToggleLatched = $false
              $script:micPath.Stroke = $script:pal.labelText
              $script:statusText = '🎙 正在转写语音…'
              Update-InlineThinking
            } elseif ($vKind -eq 'done' -and $vParts.Count -ge 2 -and $vParts[1].Length -gt 0) {
              $script:voiceRecording = $false; $script:micToggleLatched = $false
              $script:micPath.Stroke = $script:pal.labelText
              Add-History 'me' ("🎙 " + $vParts[1]) $true
              Add-PetStats 5 0
              $script:statusText = '💭 思考中…'
              Update-InlineThinking
              Trigger-PetAnim 'thinking' 22.0
              Spawn-Particle '♪' '#7FE3FF' ($script:spriteBaseX + 52) 48 6 -28 13 0.9
            } elseif ($vKind -eq 'empty' -or $vKind -eq 'short') {
              $script:voiceRecording = $false; $script:micToggleLatched = $false
              $script:micPath.Stroke = $script:pal.labelText
              $script:statusText = ''
              Update-InlineThinking
              if ($script:panelMode -eq 'chat') { Add-History 'claude' '未识别到清晰语音，请靠近麦克风按住再试一次。' $true }
            } else {
              $script:voiceRecording = $false; $script:micToggleLatched = $false
              $script:micPath.Stroke = $script:pal.labelText
            }
          }
        }
      }

      # Poll real-time thinking/tool status.txt -> renders INLINE inside Chat Log!
      if (Test-Path $script:StatusFile) {
        $si = Get-Item $script:StatusFile -ErrorAction Stop
        $smt = $si.LastWriteTimeUtc.Ticks
        if ($smt -ne $script:lastStatusMtime) {
          $sraw = Read-TextShared $script:StatusFile
          if ($null -ne $sraw) {
            $script:lastStatusMtime = $smt
            $script:statusText = $sraw.Trim()
            Update-InlineThinking
            if ($script:statusText.Length -gt 0 -and $script:anim -in @('idle', 'sleep', 'rest_nap')) { Trigger-PetAnim 'thinking' 25.0 }
          }
        }
      }

      if ($script:liveStatusCard.Visibility -eq 'Visible') {
        $script:liveStatusDot.Opacity = 0.45 + 0.55 * [Math]::Abs([Math]::Sin($now.TimeOfDay.TotalSeconds * 3.8))
      }
      if ($null -ne $script:inlineThinkTb) {
        $script:inlineThinkTb.Opacity = 0.55 + 0.45 * [Math]::Abs([Math]::Sin($now.TimeOfDay.TotalSeconds * 3.2))
      }

      # Poll bubble.txt -> replaces inline thinking smoothly with final reply text!
      if (Test-Path $script:TextFile) {
        $item = Get-Item $script:TextFile -ErrorAction Stop
        $mt = $item.LastWriteTimeUtc.Ticks
        if ($mt -ne $script:lastMtime) {
          $raw = Read-TextShared $script:TextFile
          if ($null -ne $raw) {
            $script:lastMtime = $mt
            $text = $raw.Trim()
            if ($text.Length -gt 0) { Deliver-ClaudeReply $text }
          }
        }
      }

      if ($script:shown -and ($script:panelMode -eq 'watch') -and (-not $script:bubbleHovered) -and ($now -ge $script:hideAt)) {
        Hide-LiveBubbleAnimated
      }
    }

    if ($script:IdleExitSec -gt 0 -and (-not $script:isHidden) -and (($now - $script:lastActivity).TotalSeconds -gt $script:IdleExitSec)) { Stop-And-Quit }
  } catch { Log "ERR tick: $($_.Exception.Message)" }
})

# ---- Expressive 30 FPS QQ-Pet Animation Timer ----
$script:lastAnimTick = [DateTime]::UtcNow
$script:animTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:animTimer.Interval = [TimeSpan]::FromMilliseconds(33)
$script:animTimer.Add_Tick({
  try {
    $now = [DateTime]::UtcNow
    $dt = ($now - $script:lastAnimTick).TotalSeconds; if ($dt -gt 0.25) { $dt = 0.033 }
    $script:lastAnimTick = $now; $el = ($now - $script:animStart).TotalSeconds; $tAll = $now.TimeOfDay.TotalSeconds

    for ($i = $script:particles.Count - 1; $i -ge 0; $i--) {
      $p = $script:particles[$i]; $p.age += $dt
      if ($p.age -ge $p.life) { $script:particleLayer.Children.Remove($p.el); $script:particles.RemoveAt($i) }
      else {
        $prog = $p.age / $p.life
        $p.x += ($p.vx + [Math]::Sin($p.age * 5.0) * $p.sway * 10.0) * $dt; $p.y += $p.vy * $dt
        [System.Windows.Controls.Canvas]::SetLeft($p.el, $p.x); [System.Windows.Controls.Canvas]::SetTop($p.el, $p.y)
        $p.el.Opacity = if ($prog -lt 0.2) { $prog / 0.2 } else { [Math]::Max(0, 1.0 - (($prog - 0.2) / 0.8)) }
      }
    }

    $targetLookX = 0.0; $targetLookY = 0.0
    if ($script:anim -in @('idle', 'talk', 'thinking', 'happy', 'curious_wink')) {
      $cur = Get-CursorDip; $petCx = $script:petX + $script:spriteBaseX + ($script:spriteW / 2); $petCy = $script:petY + $script:spriteBaseY + ($script:spriteH / 2)
      $cdx = $cur.X - $petCx; $cdy = $cur.Y - $petCy; $cdist = [Math]::Sqrt($cdx * $cdx + $cdy * $cdy)
      if ($cdist -gt 8 -and $cdist -lt 520) { $targetLookX = ($cdx / $cdist) * 3.8; $targetLookY = ($cdy / $cdist) * 2.2 }
    }

    $idleSec = ($now - $script:lastActivity).TotalSeconds
    if ($script:anim -eq 'idle' -and ([string]$script:cfg.petActivity -ne 'quiet') -and ($script:panelMode -eq 'watch') -and (-not $script:shown) -and ($idleSec -gt 90)) {
      $script:anim = 'sleep'; $script:animStart = $now; $script:nextZzzAt = $now.AddSeconds(0.8)
    }

    switch ($script:anim) {
      'enter' {
        $p = [Math]::Min(1.0, $el / 0.92)
        if ($p -lt 0.62) {
          $k = $p / 0.62; $easeDrop = $k * $k
          $script:sprite.Opacity = [Math]::Min(1.0, $k * 1.45); $script:spriteMove.Y = -66.0 * (1.0 - $easeDrop)
          $script:spriteScale.ScaleX = 0.78 + 0.16 * $k; $script:spriteScale.ScaleY = 0.85 + 0.22 * $k
          $script:spriteRot.Angle = [Math]::Sin($k * [Math]::PI * 2.5) * 9.0 * (1.0 - $k)
          $script:shadowScale.ScaleX = 0.35 + 0.65 * $easeDrop; $script:groundShadow.Opacity = 0.2 + 0.8 * $easeDrop
          for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = [Math]::Sin($el * 18.0 + $i * 1.5) * 3.0 }
          Set-EyeMode 'happy'
        } else {
          $k = ($p - 0.62) / 0.38
          if ($k -lt 0.12 -and $script:particles.Count -eq 0) {
            Spawn-Particle '☁' '#E6DDD2' ($script:spriteBaseX + 6)  ($script:spriteBaseY + $script:spriteH - 8) -24 -12 13 0.65
            Spawn-Particle '☁' '#E6DDD2' ($script:spriteBaseX + 84) ($script:spriteBaseY + $script:spriteH - 8) 24  -12 13 0.65
            Spawn-Particle '✨' '#FFD966' ($script:spriteBaseX + 52) 48 0 -30 14 0.85
          }
          $damp = [Math]::Exp(-6.0 * $k) * [Math]::Cos($k * 10.5)
          $script:sprite.Opacity = 1.0; $script:spriteMove.Y = 0
          $script:spriteScale.ScaleY = 1.0 - 0.20 * $damp; $script:spriteScale.ScaleX = 1.0 + 0.18 * $damp
          $script:spriteRot.Angle = 0; $script:shadowScale.ScaleX = 1.0 + 0.14 * $damp; $script:groundShadow.Opacity = 1.0
          for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = 0 }
          Set-EyeMode 'happy'
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'exit' {
        $p = [Math]::Min(1.0, $el / 1.55)
        if ($p -lt 0.55) {
          $k = $p / 0.55; $hop = [Math]::Abs([Math]::Sin($k * [Math]::PI * 2.0))
          $script:spriteMove.Y = -$hop * 10.0; $script:spriteRot.Angle = [Math]::Sin($k * [Math]::PI * 4.0) * 8.0
          $script:spriteScale.ScaleY = 1.0 + $hop * 0.06; $script:spriteScale.ScaleX = 1.0 - $hop * 0.04; $script:shadowScale.ScaleX = 1.0 - $hop * 0.18
          Set-EyeMode 'happy'; if (([int]($el * 8) % 2) -eq 0) { Set-MouthMode 'mid' } else { Set-MouthMode 'none' }
        } else {
          $k = ($p - 0.55) / 0.45
          if ($k -lt 0.15 -and $script:particles.Count -lt 2) {
            Spawn-Particle '✨' '#FFD966' ($script:spriteBaseX + 34) 52 -12 -32 14 0.7
            Spawn-Particle '✦'  '#FFB088' ($script:spriteBaseX + 68) 52 12  -32 13 0.7
          }
          $easeUp = $k * $k
          $script:spriteMove.Y = -58.0 * $easeUp; $script:spriteScale.ScaleX = 1.0 - 0.45 * $easeUp; $script:spriteScale.ScaleY = 1.0 - 0.35 * $easeUp
          $script:spriteRot.Angle = 14.0 * $easeUp; $script:sprite.Opacity = [Math]::Max(0.0, 1.0 - $k)
          $script:groundShadow.Opacity = [Math]::Max(0.0, 1.0 - $k * 1.4); $script:cardCurrent.Opacity = [Math]::Max(0.0, 1.0 - $k)
          Set-EyeMode 'happy'; Set-MouthMode 'none'
        }
        if ($p -ge 1.0) { Complete-Shutdown }
      }
      'drag' {
        $script:dragTilt += $script:dragTiltVel; $script:dragTilt *= 0.88
        $script:spriteRot.Angle = $script:dragTilt; $script:spriteScale.ScaleX = 0.96; $script:spriteScale.ScaleY = 1.06; $script:spriteMove.Y = -6
        $script:shadowScale.ScaleX = 0.55; $script:shadowScale.ScaleY = 0.55; $script:groundShadow.Opacity = 0.28
        for ($i = 0; $i -lt 4; $i++) { $ph = $tAll * 19.0 + $i * 1.55; $script:legT[$i].Y = [Math]::Sin($ph) * 4.5; $script:legT[$i].X = [Math]::Cos($ph) * 2.2 }
        Set-EyeMode 'wide'; Set-MouthMode 'o'; $script:faceShift.X = [Math]::Max(-3.5, [Math]::Min(3.5, -$script:dragTilt * 0.14)); $script:faceShift.Y = -1.2
      }
      'fall' {
        $script:fallVy += 1380.0 * $dt; $script:petY += $script:fallVy * $dt
        $script:spriteRot.Angle = [Math]::Sin($el * 16.0) * 14.0; $script:spriteScale.ScaleX = 0.92; $script:spriteScale.ScaleY = 1.12; $script:spriteMove.Y = 0
        $script:shadowScale.ScaleX = 0.45; $script:groundShadow.Opacity = 0.22
        for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = [Math]::Sin($tAll * 24.0 + $i * 1.4) * 5.0 }
        Set-EyeMode 'wide'; Set-MouthMode 'o'
        if ($script:petY -ge $script:fallTargetY) {
          $script:petY = $script:fallTargetY; Clamp-Pet; Update-PetPos; Update-BubblePos
          $script:homeX = $script:petX; $script:homeY = $script:petY; $script:cfg.petX = [math]::Round($script:petX); $script:cfg.petY = [math]::Round($script:petY); Save-Cfg
          Spawn-Particle '☁' '#E6DDD2' ($script:spriteBaseX + 4)  ($script:spriteBaseY + $script:spriteH - 8) -26 -14 14 0.75
          Spawn-Particle '☁' '#E6DDD2' ($script:spriteBaseX + 86) ($script:spriteBaseY + $script:spriteH - 8) 26  -14 14 0.75
          $script:dragTilt = 0.0; Trigger-PetAnim 'land' 0.5
        } else { Clamp-Pet; Update-PetPos; Update-BubblePos }
      }
      'land' {
        $p = [Math]::Min(1.0, $el / 0.46); $damp = [Math]::Exp(-6.2 * $p) * [Math]::Cos($p * 11.5)
        $script:spriteScale.ScaleY = 1.0 - 0.22 * $damp; $script:spriteScale.ScaleX = 1.0 + 0.19 * $damp
        $script:spriteRot.Angle = $script:dragTilt * (1.0 - $p); $script:spriteMove.Y = 0
        $script:shadowScale.ScaleX = 1.0 + 0.16 * $damp; $script:shadowScale.ScaleY = 1.0; $script:groundShadow.Opacity = 1.0
        for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].X = 0; $script:legT[$i].Y = 0 }
        Set-EyeMode 'open'; Set-MouthMode 'none'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat' {
        $p = [Math]::Min(1.0, $el / 1.85); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.22) {
          $k = $p / 0.22; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          $script:spriteRot.Angle = -4.0 * $k; Set-EyeMode 'wide'; Set-MouthMode 'open'
        } else {
          $m = ($p - 0.22) / 0.78; [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $script:spriteBaseY + $script:spriteH - 18)
          $sc = [Math]::Max(0.05, 1.0 - $m * 1.15); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $chomp = [Math]::Abs([Math]::Sin($el * 12.0)); $script:spriteMove.Y = -$chomp * 4.5
          $script:spriteScale.ScaleY = 0.96 + $chomp * 0.08; $script:spriteScale.ScaleX = 1.04 - $chomp * 0.05; $script:spriteRot.Angle = [Math]::Sin($el * 9.0) * 4.0
          $script:blushL.Opacity = 0.85; $script:blushR.Opacity = 0.85; Set-EyeMode 'happy'
          if (([int]($el * 10) % 2) -eq 0) { Set-MouthMode 'open' } else { Set-MouthMode 'mid' }
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_sweet' {
        $p = [Math]::Min(1.0, $el / 1.9); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.22) {
          $k = $p / 0.22; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'happy'; Set-MouthMode 'open'
        } else {
          $m = ($p - 0.22) / 0.78; [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $script:spriteBaseY + $script:spriteH - 18)
          $sc = [Math]::Max(0.05, 1.0 - $m * 1.2); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $sw = [Math]::Sin($el * 10.5); $script:spriteRot.Angle = $sw * 9.5; $script:spriteMove.Y = -[Math]::Abs($sw) * 8.0
          $script:spriteScale.ScaleY = 0.97 + [Math]::Abs($sw) * 0.09; $script:blushL.Opacity = 0.95; $script:blushR.Opacity = 0.95
          Set-EyeMode 'happy'; if (([int]($el * 8) % 2) -eq 0) { Set-MouthMode 'mid' } else { Set-MouthMode 'none' }
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_drink' {
        $p = [Math]::Min(1.0, $el / 1.9); $fx = $script:spriteBaseX + 46
        if ($p -lt 0.2) {
          $k = $p / 0.2; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 30) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'open'; Set-MouthMode 'o'
        } else {
          $m = ($p - 0.2) / 0.8; [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $script:spriteBaseY + $script:spriteH - 20)
          $sc = [Math]::Max(0.05, 1.0 - $m * 1.1); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $gulp = [Math]::Sin($el * 9.0); $script:spriteRot.Angle = $gulp * 7.5; $script:spriteScale.ScaleY = 0.96 + [Math]::Abs($gulp) * 0.09; $script:spriteMove.Y = -[Math]::Abs($gulp) * 4.0
          Set-EyeMode 'happy'; Set-MouthMode 'o'
        }
        if ($p -ge 1.0) { Reset-SpritePose; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_spicy' {
        $p = [Math]::Min(1.0, $el / 2.15); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.20) {
          $k = $p / 0.20; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'wide'; Set-MouthMode 'open'
        } else {
          $m = ($p - 0.20) / 0.80; $sc = [Math]::Max(0.01, 1.0 - $m * 2.2); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $hop = [Math]::Abs([Math]::Sin($el * 18.0)); $script:spriteMove.Y = -$hop * 22.0; $script:spriteMove.X = [Math]::Sin($el * 32.0) * 4.5
          $script:spriteRot.Angle = [Math]::Sin($el * 24.0) * 13.0; $script:spriteScale.ScaleY = 0.94 + $hop * 0.16; $script:shadowScale.ScaleX = 1.0 - $hop * 0.35
          $script:blushL.Opacity = 1.0; $script:blushR.Opacity = 1.0; Set-EyeMode 'wide'; Set-MouthMode 'o'
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_coffee' {
        $p = [Math]::Min(1.0, $el / 2.0); $fx = $script:spriteBaseX + 44
        if ($p -lt 0.22) {
          $k = $p / 0.22; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'open'; Set-MouthMode 'o'
        } else {
          $m = ($p - 0.22) / 0.78; $sc = [Math]::Max(0.01, 1.0 - $m * 1.8); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $script:spriteMove.X = [Math]::Sin($el * 55.0) * 3.8; $script:spriteMove.Y = -[Math]::Abs([Math]::Sin($el * 22.0)) * 9.0
          $script:spriteScale.ScaleY = 1.06 + [Math]::Sin($el * 40.0) * 0.05; $script:spriteScale.ScaleX = 0.96
          for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = -[Math]::Abs([Math]::Sin($el * 36.0 + $i * 1.4)) * 4.5 }
          Set-EyeMode 'wide'; Set-MouthMode 'mid'
        }
        if ($p -ge 1.0) { Reset-SpritePose; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_cold' {
        $p = [Math]::Min(1.0, $el / 1.9); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.22) {
          $k = $p / 0.22; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'happy'; Set-MouthMode 'open'
        } else {
          $m = ($p - 0.22) / 0.78; $sc = [Math]::Max(0.01, 1.0 - $m * 1.5); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $shiver = [Math]::Sin($el * 44.0) * (1.0 - $m * 0.4)
          $script:spriteMove.X = $shiver * 4.2; $script:spriteScale.ScaleY = 0.90; $script:spriteScale.ScaleX = 1.07; $script:spriteRot.Angle = $shiver * 5.0
          Set-EyeMode 'wide'; Set-MouthMode 'o'
        }
        if ($p -ge 1.0) { Reset-SpritePose; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_warm' {
        $p = [Math]::Min(1.0, $el / 1.95); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.22) {
          $k = $p / 0.22; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'happy'; Set-MouthMode 'open'
        } else {
          $m = ($p - 0.22) / 0.78; $sc = [Math]::Max(0.02, 1.0 - $m * 1.1); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $sigh = [Math]::Sin($el * 4.8); $script:spriteScale.ScaleY = 0.93 + $sigh * 0.06; $script:spriteScale.ScaleX = 1.06 - $sigh * 0.04
          $script:spriteRot.Angle = [Math]::Sin($el * 3.5) * 5.0; $script:blushL.Opacity = 0.9; $script:blushR.Opacity = 0.9
          Set-EyeMode 'happy'; Set-MouthMode 'mid'
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_bounce' {
        $p = [Math]::Min(1.0, $el / 2.1); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.18) {
          $k = $p / 0.18; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'happy'; Set-MouthMode 'open'
        } else {
          $m = ($p - 0.18) / 0.82; $sc = [Math]::Max(0.01, 1.0 - $m * 2.0); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $arc = [Math]::Abs([Math]::Sin($m * [Math]::PI * 3.0))
          $script:spriteMove.Y = -$arc * 28.0; $script:spriteScale.ScaleX = [Math]::Cos($m * [Math]::PI * 4.0); $script:spriteScale.ScaleY = 1.0 + $arc * 0.14
          $script:shadowScale.ScaleX = 1.0 - $arc * 0.4; $script:groundShadow.Opacity = 1.0 - $arc * 0.45
          Set-EyeMode 'happy'; Set-MouthMode 'open'
        }
        if ($p -ge 1.0) { Reset-SpritePose; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'eat_feast' {
        $p = [Math]::Min(1.0, $el / 2.3); $fx = $script:spriteBaseX + 42
        if ($p -lt 0.22) {
          $k = $p / 0.22; $fy = 12 + ($script:spriteBaseY + $script:spriteH - 28) * ($k * $k)
          [System.Windows.Controls.Canvas]::SetLeft($script:propFood, $fx); [System.Windows.Controls.Canvas]::SetTop($script:propFood, $fy)
          Set-EyeMode 'wide'; Set-MouthMode 'open'
        } elseif ($p -lt 0.56) {
          $m = ($p - 0.22) / 0.34; $sc = [Math]::Max(0.01, 1.0 - $m * 1.4); $script:propFoodScale.ScaleX = $sc; $script:propFoodScale.ScaleY = $sc
          $chomp = [Math]::Abs([Math]::Sin($el * 14.0)); $script:spriteMove.Y = -$chomp * 6.0; $script:blushL.Opacity = 0.9; $script:blushR.Opacity = 0.9
          Set-EyeMode 'happy'; if (([int]($el * 10) % 2) -eq 0) { Set-MouthMode 'open' } else { Set-MouthMode 'mid' }
        } else {
          $k = ($p - 0.56) / 0.44; $arc = [Math]::Sin([Math]::PI * $k)
          $script:propFood.Visibility = 'Collapsed'
          $script:spriteMove.Y = -$arc * 34.0; $script:spriteScale.ScaleX = [Math]::Cos($k * [Math]::PI * 2.0); $script:spriteScale.ScaleY = 1.0 + $arc * 0.16
          $script:shadowScale.ScaleX = 1.0 - $arc * 0.45; $script:groundShadow.Opacity = 1.0 - $arc * 0.5; $script:blushL.Opacity = 1.0; $script:blushR.Opacity = 1.0
          Set-EyeMode 'happy'; Set-MouthMode 'none'
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'blow_bubble' {
        $p = [Math]::Min(1.0, $el / 2.6)
        $puff = [Math]::Sin($el * 5.2)
        $script:spriteScale.ScaleX = 1.04 + [Math]::Max(0, $puff) * 0.06
        $script:spriteScale.ScaleY = 0.98 - [Math]::Max(0, $puff) * 0.03
        $script:spriteRot.Angle = -3.5 + [Math]::Sin($el * 2.5) * 3.0
        $script:spriteMove.Y = -[Math]::Abs([Math]::Sin($el * 2.6)) * 3.0
        Set-EyeMode 'happy'; Set-MouthMode 'o'
        if ($now -ge $script:nextBubbleAt -and $p -lt 0.85) {
          $bGlyph = if ((Get-Random -Minimum 0 -Maximum 2) -eq 0) { '🫧' } else { '○' }
          $bCols  = @('#7FE3FF', '#B8E8FF', '#FFD1EC', '#C8F4DE')
          $bCol   = $bCols[(Get-Random -Minimum 0 -Maximum $bCols.Count)]
          $bSz    = Get-Random -Minimum 12 -Maximum 18
          Spawn-Particle $bGlyph $bCol ($script:spriteBaseX + 66) ($script:spriteBaseY + 34) (Get-Random -Minimum 10 -Maximum 24) (Get-Random -Minimum -38 -Maximum -22) $bSz 1.75
          $script:nextBubbleAt = $now.AddMilliseconds(430)
        }
        if ($p -ge 1.0) { Reset-SpritePose; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_wizard' {
        $p = [Math]::Min(1.0, $el / 1.75); $hover = [Math]::Sin([Math]::PI * $p)
        $script:spriteMove.Y = -$hover * 26.0 - [Math]::Sin($el * 8.5) * 4.0; $script:spriteRot.Angle = [Math]::Sin($el * 6.5) * 8.0
        $script:shadowScale.ScaleX = 1.0 - $hover * 0.38; $script:groundShadow.Opacity = 1.0 - $hover * 0.48
        if ($now -ge $script:nextOutfitFxAt -and $p -lt 0.85) {
          $ang = $el * 5.2
          Spawn-Particle '✧' '#FFE270' ($script:spriteBaseX + 50 + [Math]::Cos($ang) * 34) (50 + [Math]::Sin($ang) * 14) ([Math]::Cos($ang) * 14) -24 14 1.15
          Spawn-Particle '★' '#7FE3FF' ($script:spriteBaseX + 50 - [Math]::Cos($ang) * 34) (50 - [Math]::Sin($ang) * 14) (-[Math]::Cos($ang) * 14) -28 13 1.1
          $script:nextOutfitFxAt = $now.AddMilliseconds(280)
        }
        Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_neko' {
        $p = [Math]::Min(1.0, $el / 1.45); $hop = [Math]::Abs([Math]::Sin($el * 9.0))
        $script:spriteMove.Y = -$hop * 12.0; $script:spriteRot.Angle = [Math]::Sin($el * 9.0) * 11.0
        $script:blushL.Opacity = 0.9; $script:blushR.Opacity = 0.9; Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_chef' {
        $p = [Math]::Min(1.0, $el / 1.45); $toss = [Math]::Abs([Math]::Sin($el * 11.0))
        $script:spriteMove.Y = -$toss * 10.0; $script:spriteRot.Angle = [Math]::Sin($el * 11.0) * 9.0; $script:spriteScale.ScaleY = 0.96 + $toss * 0.1
        Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_astro' {
        $p = [Math]::Min(1.0, $el / 1.85); $floatY = [Math]::Sin([Math]::PI * $p)
        $script:spriteMove.Y = -$floatY * 32.0; $script:spriteRot.Angle = [Math]::Sin($p * [Math]::PI * 2.0) * 20.0
        $script:shadowScale.ScaleX = 1.0 - $floatY * 0.48; $script:groundShadow.Opacity = 1.0 - $floatY * 0.58
        for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = [Math]::Sin($el * 8.0 + $i) * 3.5 }
        if ($now -ge $script:nextOutfitFxAt -and $p -lt 0.85) {
          Spawn-Particle '✦' '#6CE8FF' ($script:spriteBaseX + (Get-Random -Minimum 14 -Maximum 86)) 82 (Get-Random -Minimum -14 -Maximum 15) 18 12 0.95
          Spawn-Particle '★' '#F5C443' ($script:spriteBaseX + (Get-Random -Minimum 10 -Maximum 92)) 36 (Get-Random -Minimum -18 -Maximum 19) -26 13 1.2
          $script:nextOutfitFxAt = $now.AddMilliseconds(260)
        }
        Set-EyeMode 'wide'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_ninja' {
        $p = [Math]::Min(1.0, $el / 1.65)
        if ($p -lt 0.30) {
          $k = $p / 0.30; $script:sprite.Opacity = [Math]::Max(0.18, 1.0 - $k * 0.82); $script:spriteMove.X = -20.0 * $k; $script:spriteRot.Angle = -16.0 * $k
        } elseif ($p -lt 0.68) {
          $k = ($p - 0.30) / 0.38; $script:sprite.Opacity = 0.18 + $k * 0.82; $script:spriteMove.X = -20.0 + 40.0 * $k; $script:spriteMove.Y = -[Math]::Sin([Math]::PI * $k) * 24.0; $script:spriteRot.Angle = 16.0 * $k
        } else {
          $k = ($p - 0.68) / 0.32; $script:sprite.Opacity = 1.0; $script:spriteMove.X = 20.0 * (1.0 - $k); $script:spriteRot.Angle = 16.0 * (1.0 - $k)
        }
        if ($now -ge $script:nextOutfitFxAt -and $p -lt 0.82) {
          Spawn-Particle '💨' '#DCE3EE' ($script:spriteBaseX + 48) 64 (Get-Random -Minimum -26 -Maximum 27) -12 15 0.85
          Spawn-Particle '✦' '#FF4D5A' ($script:spriteBaseX + (Get-Random -Minimum 16 -Maximum 86)) 46 (Get-Random -Minimum -20 -Maximum 21) -30 13 1.0
          $script:nextOutfitFxAt = $now.AddMilliseconds(240)
        }
        Set-EyeMode 'wink'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_pirate' {
        $p = [Math]::Min(1.0, $el / 1.80); $sw = [Math]::Sin($el * 9.0)
        $script:spriteRot.Angle = $sw * 14.0; $script:spriteMove.Y = -[Math]::Abs($sw) * 14.0; $script:spriteScale.ScaleY = 0.96 + [Math]::Abs($sw) * 0.12
        if ($now -ge $script:nextOutfitFxAt -and $p -lt 0.85) {
          Spawn-Particle '🪙' '#FFD04D' ($script:spriteBaseX + (Get-Random -Minimum 12 -Maximum 90)) 26 (Get-Random -Minimum -24 -Maximum 25) -34 15 1.2
          Spawn-Particle '✨' '#F5C443' ($script:spriteBaseX + (Get-Random -Minimum 16 -Maximum 86)) 46 (Get-Random -Minimum -18 -Maximum 19) -28 14 1.05
          $script:nextOutfitFxAt = $now.AddMilliseconds(250)
        }
        Set-EyeMode 'wink'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'outfit_mecha' {
        $p = [Math]::Min(1.0, $el / 1.95)
        if ($p -lt 0.20) {
          $k = $p / 0.20; $script:spriteScale.ScaleY = 1.0 - 0.20 * $k; $script:spriteScale.ScaleX = 1.0 + 0.18 * $k
        } else {
          $k = ($p - 0.20) / 0.80; $arc = [Math]::Sin([Math]::PI * $k)
          $script:spriteMove.Y = -$arc * 38.0; $script:spriteMove.X = [Math]::Sin($el * 52.0) * 2.6 * $arc
          $script:spriteScale.ScaleY = 1.0 + $arc * 0.14; $script:spriteScale.ScaleX = 1.0 - $arc * 0.06
          $script:spriteRot.Angle = [Math]::Sin($k * [Math]::PI * 2.0) * 10.0
          $script:shadowScale.ScaleX = 1.0 - $arc * 0.5; $script:groundShadow.Opacity = 1.0 - $arc * 0.55
        }
        if ($now -ge $script:nextOutfitFxAt -and $p -lt 0.86) {
          Spawn-Particle '⚡' '#42F5FF' ($script:spriteBaseX + (Get-Random -Minimum 10 -Maximum 92)) 38 (Get-Random -Minimum -26 -Maximum 27) -36 16 1.1
          Spawn-Particle '✦' '#FF5CA8' ($script:spriteBaseX + 86) 34 22 -32 15 1.05
          Spawn-Particle '🔥' '#FFD04D' ($script:spriteBaseX + (Get-Random -Minimum 26 -Maximum 76)) 82 (Get-Random -Minimum -10 -Maximum 11) 24 14 0.85
          $script:nextOutfitFxAt = $now.AddMilliseconds(220)
        }
        Set-EyeMode 'wide'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'dress_up' {
        $p = [Math]::Min(1.0, $el / 1.15)
        if ($p -lt 0.16) { $k = $p / 0.16; $script:spriteScale.ScaleY = 1.0 - 0.16 * $k; $script:spriteScale.ScaleX = 1.0 + 0.14 * $k }
        elseif ($p -lt 0.72) {
          $k = ($p - 0.16) / 0.56; $arc = [Math]::Sin([Math]::PI * $k)
          $script:spriteMove.Y = -$arc * 24.0; $script:spriteScale.ScaleX = [Math]::Cos($k * [Math]::PI * 2.0); $script:spriteScale.ScaleY = 1.0 + $arc * 0.1
          $script:shadowScale.ScaleX = 1.0 - $arc * 0.35; $script:groundShadow.Opacity = 1.0 - $arc * 0.4; Set-EyeMode 'happy'; $script:blushL.Opacity = 0.8; $script:blushR.Opacity = 0.8
        } else {
          $k = ($p - 0.72) / 0.28; $sq = [Math]::Sin([Math]::PI * $k)
          $script:spriteMove.Y = 0; $script:spriteScale.ScaleX = 1.0 + 0.1 * $sq; $script:spriteScale.ScaleY = 1.0 - 0.12 * $sq
          $script:shadowScale.ScaleX = 1.0 + 0.1 * $sq; $script:groundShadow.Opacity = 1.0; Set-EyeMode 'happy'; $script:blushL.Opacity = 0.8 * (1.0 - $k); $script:blushR.Opacity = $script:blushL.Opacity
        }
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'play_ball' {
        $p = [Math]::Min(1.0, $el / 2.6); $bCycle = ($el * 1.45) % 1.0; $bArc = [Math]::Sin([Math]::PI * $bCycle)
        $bx = $script:spriteBaseX + $script:spriteW + 4 + [Math]::Sin($el * 2.4) * 6; $by = $script:spriteBaseY + $script:spriteH - 14 - $bArc * 38.0
        [System.Windows.Controls.Canvas]::SetLeft($script:propBall, $bx); [System.Windows.Controls.Canvas]::SetTop($script:propBall, $by)
        $tap = if ($bCycle -lt 0.25) { [Math]::Sin([Math]::PI * ($bCycle / 0.25)) } else { 0.0 }
        $script:spriteMove.Y = -$tap * 10.0; $script:spriteRot.Angle = 5.0 * $tap; $script:spriteScale.ScaleY = 1.0 + $tap * 0.08
        $targetLookX = 4.2; $targetLookY = -$bArc * 3.0; Set-EyeMode 'open'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'play_butterfly' {
        $p = [Math]::Min(1.0, $el / 3.0); $bfX = $script:spriteBaseX - 8 + $p * ($script:spriteW + 18); $bfY = 26 + [Math]::Sin($el * 6.5) * 14.0
        [System.Windows.Controls.Canvas]::SetLeft($script:propButterfly, $bfX); [System.Windows.Controls.Canvas]::SetTop($script:propButterfly, $bfY)
        $targetLookX = (($bfX - ($script:spriteBaseX + 50)) / 50.0) * 4.5; $targetLookY = -3.0
        if ($p -gt 0.42 -and $p -lt 0.68) { $k = ($p - 0.42) / 0.26; $j = [Math]::Sin([Math]::PI * $k); $script:spriteMove.Y = -$j * 16.0; $script:shadowScale.ScaleX = 1.0 - $j * 0.25 }
        else { $script:spriteMove.Y = 0; $script:shadowScale.ScaleX = 1.0 }
        $script:spriteRot.Angle = $targetLookX * 1.4; Set-EyeMode 'open'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'spin_joy' {
        $p = [Math]::Min(1.0, $el / 0.95); $arc = [Math]::Sin([Math]::PI * $p)
        $script:spriteMove.Y = -$arc * 20.0; $script:spriteScale.ScaleX = [Math]::Cos($p * [Math]::PI * 2.0); $script:spriteScale.ScaleY = 1.0 + $arc * 0.08
        $script:shadowScale.ScaleX = 1.0 - $arc * 0.3; $script:groundShadow.Opacity = 1.0 - $arc * 0.35; Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds(5) }
      }
      'shy_blush' {
        $p = [Math]::Min(1.0, $el / 1.25); $script:spriteRot.Angle = [Math]::Sin($el * 9.0) * 9.5 * (1.0 - $p * 0.3); $script:spriteScale.ScaleY = 0.96 + [Math]::Sin($el * 5.0) * 0.03
        $script:blushL.Opacity = if ($p -lt 0.8) { 0.95 } else { (1.0 - $p) / 0.2 * 0.95 }; $script:blushR.Opacity = $script:blushL.Opacity; Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds(5) }
      }
      'super_jump' {
        $p = [Math]::Min(1.0, $el / 0.95); $arc = [Math]::Sin([Math]::PI * $p)
        $script:spriteMove.Y = -$arc * 32.0; $script:spriteScale.ScaleY = 1.0 + $arc * 0.14; $script:spriteScale.ScaleX = 1.0 - $arc * 0.1; $script:spriteRot.Angle = [Math]::Sin($p * [Math]::PI * 2) * 8.0
        $script:shadowScale.ScaleX = 1.0 - $arc * 0.45; $script:groundShadow.Opacity = 1.0 - $arc * 0.5; Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds(5) }
      }
      'music_groove' {
        $p = [Math]::Min(1.0, $el / 1.5); $sw = [Math]::Sin($el * 9.5)
        $script:spriteRot.Angle = $sw * 8.5; $script:spriteMove.Y = -[Math]::Abs($sw) * 5.5; $script:spriteScale.ScaleY = 0.95 + [Math]::Abs($sw) * 0.1
        $script:blushL.Opacity = 0.65; $script:blushR.Opacity = 0.65
        for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = -[Math]::Max(0, [Math]::Sin($el * 11 + $i * 1.5)) * 3.5 }
        Set-EyeMode 'happy'
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds(5) }
      }
      'curious_wink' {
        $p = [Math]::Min(1.0, $el / 1.05); $script:spriteRot.Angle = [Math]::Sin([Math]::PI * $p) * 9.0; $script:spriteMove.Y = -[Math]::Sin([Math]::PI * $p) * 5.0; Set-EyeMode 'wink'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds(5) }
      }
      'happy' {
        $p = [Math]::Min(1.0, $el / 1.15); $hopPh = ($el * 2.6) % 1.0; $jump = if ($el -lt 0.78) { [Math]::Sin([Math]::PI * $hopPh) } else { 0.0 }
        $script:spriteMove.Y = -$jump * 15.0; $script:spriteScale.ScaleY = 1.0 + ($jump - 0.3) * 0.12; $script:spriteScale.ScaleX = 1.0 - ($jump - 0.3) * 0.08
        $script:spriteRot.Angle = [Math]::Sin($el * 12.0) * 5.0 * (1.0 - $p); $script:shadowScale.ScaleX = 1.0 - $jump * 0.25; $script:groundShadow.Opacity = 1.0 - $jump * 0.35
        $script:blushL.Opacity = if ($p -lt 0.8) { 0.85 } else { (1.0 - $p) / 0.2 * 0.85 }; $script:blushR.Opacity = $script:blushL.Opacity; Set-EyeMode 'happy'; Set-MouthMode 'none'
        if ($p -ge 1.0) { Reset-SpritePose; $script:blushL.Opacity = 0; $script:blushR.Opacity = 0; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-Random -Minimum 4 -Maximum 8)) }
      }
      'talk' {
        if ($now -ge $script:animEnd) { Reset-SpritePose; Set-MouthMode 'none'; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-Random -Minimum 4 -Maximum 9)) }
        else {
          if ($el -lt 0.36) { $j = [Math]::Sin([Math]::PI * ($el / 0.36)); $script:spriteMove.Y = -$j * 12.0; $script:spriteScale.ScaleY = 1.0 + $j * 0.09; $script:spriteScale.ScaleX = 1.0 - $j * 0.06; $script:shadowScale.ScaleX = 1.0 - $j * 0.2 }
          else { $bob = [Math]::Abs([Math]::Sin($el * 7.5)) * 3.2; $script:spriteMove.Y = -$bob; $script:spriteScale.ScaleY = 1.0 + [Math]::Sin($el * 10.0) * 0.03; $script:spriteScale.ScaleX = 1.0 - [Math]::Sin($el * 10.0) * 0.02; $script:shadowScale.ScaleX = 1.0 - $bob * 0.02 }
          $script:spriteRot.Angle = [Math]::Sin($el * 5.2) * 3.8
          $mPhase = [int]($el * 9.0) % 4
          if ($mPhase -eq 0 -or $mPhase -eq 2) { Set-MouthMode 'open' } elseif ($mPhase -eq 1) { Set-MouthMode 'mid' } else { Set-MouthMode 'none' }
          Set-EyeMode 'open'
        }
      }
      'thinking' {
        if ($now -ge $script:animEnd) { $script:thinkDots.Visibility = 'Collapsed'; Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds(4) }
        else {
          $script:thinkDots.Visibility = 'Visible'; $script:spriteRot.Angle = 5.5 + [Math]::Sin($el * 2.2) * 2.5; $script:spriteScale.ScaleY = 1.0 + [Math]::Sin($el * 2.6) * 0.025
          $script:spriteMove.Y = 0; $targetLookX = 2.8; $targetLookY = -2.4
          for ($i = 0; $i -lt 3; $i++) { $script:thinkDotEl[$i].Y = -[Math]::Max(0, [Math]::Sin($el * 5.5 - $i * 0.85)) * 5.5 }
          Set-EyeMode 'open'
        }
      }
      'stroll' {
        $p = [Math]::Min(1.0, $el / $script:walkDur); $ease = if ($p -lt 0.5) { 2.0 * $p * $p } else { 1.0 - [Math]::Pow(-2.0 * $p + 2.0, 2) / 2.0 }
        $script:petX = $script:walkStartX + ($script:walkTargetX - $script:walkStartX) * $ease; $script:petY = $script:walkStartY + ($script:walkTargetY - $script:walkStartY) * $ease
        $gait = $el * 12.5
        $script:legT[0].Y = -[Math]::Max(0, [Math]::Sin($gait)) * 4.5; $script:legT[1].Y = -[Math]::Max(0, [Math]::Sin($gait + 1.2)) * 4.5
        $script:legT[2].Y = -[Math]::Max(0, [Math]::Sin($gait + 3.14)) * 4.5; $script:legT[3].Y = -[Math]::Max(0, [Math]::Sin($gait + 4.34)) * 4.5
        $stepBob = [Math]::Abs([Math]::Sin($gait)) * 3.5; $script:spriteMove.Y = -$stepBob; $script:spriteRot.Angle = [Math]::Sin($gait) * 3.8 + $script:walkDir * 2.2; $script:shadowScale.ScaleX = 1.0 - $stepBob * 0.03
        $targetLookX = $script:walkDir * 3.5; $targetLookY = $script:walkDirY * 2.2; Set-EyeMode 'open'
        Clamp-Pet; Update-PetPos; Update-BubblePos
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'hop' {
        $p = [Math]::Min(1.0, $el / 0.72)
        if ($p -lt 0.18) { $k = $p / 0.18; $script:spriteScale.ScaleY = 1.0 - 0.15 * $k; $script:spriteScale.ScaleX = 1.0 + 0.13 * $k; $script:spriteMove.Y = 0 }
        elseif ($p -lt 0.76) { $k = ($p - 0.18) / 0.58; $arc = [Math]::Sin([Math]::PI * $k); $script:spriteMove.Y = -$arc * 22.0; $script:spriteScale.ScaleY = 1.0 + $arc * 0.12; $script:spriteScale.ScaleX = 1.0 - $arc * 0.09; $script:spriteRot.Angle = [Math]::Sin([Math]::PI * 2 * $k) * 5.0; $script:shadowScale.ScaleX = 1.0 - $arc * 0.38; $script:groundShadow.Opacity = 1.0 - $arc * 0.45; for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = $arc * 2.0 } }
        else { $k = ($p - 0.76) / 0.24; $sq = [Math]::Sin([Math]::PI * $k); $script:spriteMove.Y = 0; $script:spriteScale.ScaleY = 1.0 - 0.14 * $sq; $script:spriteScale.ScaleX = 1.0 + 0.12 * $sq; $script:spriteRot.Angle = 0; $script:shadowScale.ScaleX = 1.0 + 0.12 * $sq; $script:groundShadow.Opacity = 1.0; for ($i = 0; $i -lt 4; $i++) { $script:legT[$i].Y = 0 } }
        Set-EyeMode 'open'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'look_around' {
        $p = [Math]::Min(1.0, $el / 2.2)
        if ($p -lt 0.35) { $k = [Math]::Sin([Math]::PI * ($p / 0.35) * 0.5); $script:spriteRot.Angle = -7.0 * $k; $targetLookX = -4.2; $targetLookY = -1.2 }
        elseif ($p -lt 0.75) { $k = ($p - 0.35) / 0.40; $script:spriteRot.Angle = -7.0 + 14.0 * $k; $targetLookX = 4.2; $targetLookY = -1.0 }
        else { $k = ($p - 0.75) / 0.25; $script:spriteRot.Angle = 7.0 * (1.0 - $k); $targetLookX = 0; $targetLookY = 0 }
        $script:spriteScale.ScaleY = 1.0 + [Math]::Sin($el * 3.0) * 0.025; Set-EyeMode 'open'
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'stretch' {
        $p = [Math]::Min(1.0, $el / 1.5)
        if ($p -lt 0.3) { $k = $p / 0.3; $script:spriteScale.ScaleX = 1.0 + 0.15 * $k; $script:spriteScale.ScaleY = 1.0 - 0.16 * $k; $script:shadowScale.ScaleX = 1.0 + 0.15 * $k }
        elseif ($p -lt 0.72) { $script:spriteScale.ScaleX = 1.15; $script:spriteScale.ScaleY = 0.84 + [Math]::Sin($el * 5.0) * 0.015; $script:shadowScale.ScaleX = 1.15; Set-EyeMode 'happy' }
        else { $k = ($p - 0.72) / 0.28; $script:spriteScale.ScaleX = 1.15 - 0.15 * $k; $script:spriteScale.ScaleY = 0.84 + 0.16 * $k; $script:shadowScale.ScaleX = 1.15 - 0.15 * $k; Set-EyeMode 'open' }
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'rest_nap' {
        $p = [Math]::Min(1.0, $el / 4.2); $breath = [Math]::Sin($el * 2.1)
        $script:spriteScale.ScaleY = 0.90 + $breath * 0.03; $script:spriteScale.ScaleX = 1.08 - $breath * 0.02; $script:spriteRot.Angle = [Math]::Sin($el * 0.9) * 4.5; $script:spriteMove.Y = 2.0; Set-EyeMode 'closed'
        if ($now -ge $script:nextZzzAt) { $zCol = if ($script:isLightNow) { '#9A7D68' } else { '#CBD5FF' }; Spawn-Particle 'z' $zCol ($script:spriteBaseX + 78) 54 9 -20 12 1.6; $script:nextZzzAt = $now.AddMilliseconds(1600) }
        if ($p -ge 1.0) { Reset-SpritePose; $script:anim = 'idle'; $script:nextActionAt = $now.AddSeconds((Get-NextActionDelay)) }
      }
      'sleep' {
        $breath = [Math]::Sin($tAll * 1.45); $script:spriteScale.ScaleY = 0.91 + $breath * 0.035; $script:spriteScale.ScaleX = 1.06 - $breath * 0.025
        $script:spriteRot.Angle = 3.0; $script:spriteMove.Y = 1.5; Set-EyeMode 'closed'; Set-MouthMode 'none'
        if ($now -ge $script:nextZzzAt) {
          $g = if ((Get-Random -Minimum 0 -Maximum 2) -eq 0) { 'z' } else { 'Z' }; $sz = if ($g -eq 'Z') { 14 } else { 11 }
          $zCol = if ($script:isLightNow) { '#9A7D68' } else { '#CBD5FF' }
          Spawn-Particle $g $zCol ($script:spriteBaseX + 78) 54 10 -22 $sz 1.8; $script:nextZzzAt = $now.AddMilliseconds((Get-Random -Minimum 1500 -Maximum 2600))
        }
        if ($idleSec -lt 90) { Reset-SpritePose; Trigger-PetAnim 'hop' 0.55 }
      }
      default {
        $breath = [Math]::Sin($tAll * 2.3); $script:spriteScale.ScaleY = 1.0 + $breath * 0.028; $script:spriteScale.ScaleX = 1.0 - $breath * 0.016
        $script:spriteRot.Angle = [Math]::Sin($tAll * 0.9) * 1.1; $script:spriteMove.Y = 0; $script:shadowScale.ScaleX = 1.0 - $breath * 0.02; $script:groundShadow.Opacity = 1.0
        if ($now -ge $script:nextBlinkAt) {
          $script:blinkUntil = $now.AddMilliseconds(125)
          if ($script:doubleBlink) { $script:doubleBlink = $false; $script:nextBlinkAt = $now.AddMilliseconds((Get-Random -Minimum 2600 -Maximum 5800)) }
          elseif ((Get-Random -Minimum 0 -Maximum 5) -eq 0) { $script:doubleBlink = $true; $script:nextBlinkAt = $now.AddMilliseconds(260) }
          else { $script:nextBlinkAt = $now.AddMilliseconds((Get-Random -Minimum 2400 -Maximum 5600)) }
        }
        if ($now -lt $script:blinkUntil) { Set-EyeMode 'closed' } else { Set-EyeMode 'open' }
        # Luxury outfit ambient aura shimmer (for high-tier outfits >= 160分, suppressed in quiet mode)
        $curOutId = if ($script:tryOnOutfit) { $script:tryOnOutfit } else { [string]$script:cfg.outfit }
        if (([string]$script:cfg.petActivity -ne 'quiet') -and ($now -ge $script:nextAmbientFxAt) -and ($curOutId -in @('wizard', 'astro', 'ninja', 'pirate', 'mecha'))) {
          $ambInfo = switch ($curOutId) {
            'wizard' { @('✧', '#FFE270') }
            'astro'  { @('✦', '#6CE8FF') }
            'ninja'  { @('✦', '#FF4D5A') }
            'pirate' { @('✨', '#FFD04D') }
            'mecha'  { @('⚡', '#42F5FF') }
          }
          Spawn-Particle $ambInfo[0] $ambInfo[1] ($script:spriteBaseX + (Get-Random -Minimum 14 -Maximum 88)) (Get-Random -Minimum 34 -Maximum 68) (Get-Random -Minimum -10 -Maximum 11) -20 12 1.35
          $script:nextAmbientFxAt = $now.AddMilliseconds((Get-Random -Minimum 3200 -Maximum 5600))
        }
        if (([string]$script:cfg.petActivity -ne 'quiet') -and ($now -ge $script:nextActionAt) -and ($script:panelMode -eq 'watch') -and (-not $script:shown)) {
          $curHour = (Get-Date).Hour; $curMin = (Get-Date).Minute
          $isLateNight = ($curHour -ge 23 -and $curMin -ge 30) -or ($curHour -lt 6)
          if ($isLateNight -and (Get-Random -Minimum 0 -Maximum 3) -eq 0) {
            Spawn-Particle '☾' '#CBD5FF' ($script:spriteBaseX + 76) 46 6 -18 13 1.7
            $script:nextZzzAt = $now.AddSeconds(0.6); Trigger-PetAnim 'rest_nap' 4.5
          } elseif ($script:cfg.showStats -and $script:petState.hunger -lt 25 -and (Get-Random -Minimum 0 -Maximum 4) -eq 0) {
            Spawn-Particle '🍙?' '#E09B3D' ($script:spriteBaseX + 74) 50 6 -22 13 1.5; Trigger-PetAnim 'look_around' 1.8
          } else {
            $roll = Get-Random -Minimum 0 -Maximum 100
            if ($roll -lt 22)     { Start-NaturalStroll }
            elseif ($roll -lt 36) { Trigger-PetAnim 'blow_bubble' 2.6 }
            elseif ($roll -lt 48) { Trigger-PetAnim 'play_ball' 2.6 }
            elseif ($roll -lt 60) { Trigger-PetAnim 'play_butterfly' 3.0 }
            elseif ($roll -lt 72) { Trigger-PetAnim 'hop' 0.72 }
            elseif ($roll -lt 82) { Trigger-PetAnim 'look_around' 2.2 }
            elseif ($roll -lt 90) { Trigger-PetAnim 'stretch' 1.5 }
            elseif ($roll -lt 96) { Trigger-PetAnim 'spin_joy' 0.95 }
            else                  { $script:nextZzzAt = $now.AddSeconds(0.5); Trigger-PetAnim 'rest_nap' 4.2 }
          }
        }
      }
    }
    # Concentric Voice / Speech Aura Ring animation (recording = warm red, TTS speaking = sky cyan)
    $ttsActive = $false
    if ($script:cfg.ttsEnabled -and (Test-Path $script:SpeakTsFile)) {
      try {
        $stTicks = [long](Read-TextShared $script:SpeakTsFile).Trim()
        if ($stTicks -gt $now.Ticks) { $ttsActive = $true }
      } catch {}
    }
    if ($script:voiceRecording -or $ttsActive) {
      $ringCol = if ($script:voiceRecording) { Br '#E05252' } else { Br '#58C4F6' }
      $script:voiceAura1.Stroke = $ringCol; $script:voiceAura2.Stroke = $ringCol
      $ph1 = ($tAll * 0.95) % 1.0
      $ph2 = (($tAll * 0.95) + 0.5) % 1.0
      $script:voiceAura1Sc.ScaleX = 0.72 + $ph1 * 0.52; $script:voiceAura1Sc.ScaleY = $script:voiceAura1Sc.ScaleX
      $script:voiceAura1.Opacity  = (1.0 - $ph1) * 0.42
      $script:voiceAura2Sc.ScaleX = 0.72 + $ph2 * 0.52; $script:voiceAura2Sc.ScaleY = $script:voiceAura2Sc.ScaleX
      $script:voiceAura2.Opacity  = (1.0 - $ph2) * 0.42
    } elseif ($script:voiceAura1.Opacity -gt 0 -or $script:voiceAura2.Opacity -gt 0) {
      $script:voiceAura1.Opacity = 0; $script:voiceAura2.Opacity = 0
    }

    if ($script:anim -notin @('drag', 'fall')) {
      $script:faceShift.X = $script:faceShift.X + ($targetLookX - $script:faceShift.X) * 0.18
      $script:faceShift.Y = $script:faceShift.Y + ($targetLookY - $script:faceShift.Y) * 0.18
    }

    # Edge-Dock Magnetic Peek smooth spring interpolation (tucks half-body into screen edge when idle!)
    $shouldTuck = ($script:dockSide -ne '' -and $script:panelMode -eq 'watch' -and (-not $script:shown) -and (-not $script:petHovered) -and (-not $script:isDragging) -and ($now -ge $script:dockLeaveAt))
    $script:dockTarget = if ($shouldTuck) { if ($script:dockSide -eq 'left') { -54.0 } else { 54.0 } } else { 0.0 }
    if ([Math]::Abs($script:dockTarget - $script:dockOffset) -gt 0.25) {
      $script:dockOffset += ($script:dockTarget - $script:dockOffset) * 0.20
      $script:petDockMove.X = $script:dockOffset
    } elseif ($script:dockOffset -ne $script:dockTarget) {
      $script:dockOffset = $script:dockTarget
      $script:petDockMove.X = $script:dockOffset
    }
    if ($shouldTuck -and $script:anim -eq 'idle') {
      $script:spriteRot.Angle = if ($script:dockSide -eq 'left') { 7.5 } else { -7.5 }
    }

    # Multi-Agent Butler Active Badge gentle floating pulse
    if ($script:runningAgentCount -gt 0 -and (-not $script:isHidden)) {
      if ($script:agentWorkBadge.Visibility -ne 'Visible') { $script:agentWorkBadge.Visibility = 'Visible' }
      $script:agentWorkMove.Y = [Math]::Sin($tAll * 3.8) * 3.2
      $script:agentWorkBadge.Opacity = 0.72 + 0.28 * [Math]::Abs([Math]::Sin($tAll * 2.6))
    } elseif ($script:agentWorkBadge.Visibility -ne 'Collapsed') {
      $script:agentWorkBadge.Visibility = 'Collapsed'
    }
  } catch { Log "ERR anim: $($_.Exception.Message)" }
})

# ---- Run Application ----
$script:app = New-Object System.Windows.Application
$script:app.ShutdownMode = 'OnExplicitShutdown'
$script:app.Add_Exit({ Dispose-TrayIcon })
$script:poll.Start()
$script:animTimer.Start()
Log 'running app'
$script:app.Run($script:winPet)
