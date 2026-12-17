param()

$ErrorActionPreference = 'Continue'
$lv          = $PSScriptRoot
$cfgFile     = Join-Path $lv 'config.json'
$inboxFile   = Join-Path $lv 'inbox.txt'
$bubFile     = Join-Path $lv 'bubble.txt'
$voiceCmd    = Join-Path $lv 'voice_cmd.txt'
$voiceState  = Join-Path $lv 'voice_state.txt'
$sysAudioLog = Join-Path $lv 'sys_audio.txt'
$speakTsFile = Join-Path $lv 'speaking.ts'
$pauseFile   = Join-Path $lv 'paused.flag'
$logFile     = Join-Path $lv 'voice.log'
$utf8        = New-Object System.Text.UTF8Encoding($false)

Add-Type -AssemblyName System.Speech

function VLog([string]$msg) {
  try {
    [IO.File]::AppendAllText($logFile, ("{0:HH:mm:ss.fff} {1}`r`n" -f (Get-Date), $msg), $utf8)
  } catch {}
}

function Write-Safe([string]$path, [string]$txt) {
  for ($i = 0; $i -lt 4; $i++) {
    try { [IO.File]::WriteAllText($path, $txt, $utf8); return } catch { Start-Sleep -Milliseconds 18 }
  }
}

function Read-Safe([string]$path) {
  if (-not (Test-Path $path)) { return '' }
  for ($i = 0; $i -lt 4; $i++) {
    $fs = $null; $sr = $null
    try {
      $fs = New-Object System.IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
      return $sr.ReadToEnd()
    } catch { Start-Sleep -Milliseconds 18 }
    finally { if ($sr) { $sr.Dispose() } elseif ($fs) { $fs.Dispose() } }
  }
  return ''
}

[IO.File]::WriteAllText($logFile, '', $utf8)
Write-Safe $voiceState ''
VLog "voice-service starting pid=$PID"

# ---- Native Windows WASAPI (Mic Capture + System Loopback) & 16kHz PCM Resampler + Push-to-Talk Key Probe ----
$csCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

public class NativeWasapiAudio {
  [StructLayout(LayoutKind.Sequential)]
  public struct WAVEFORMATEX {
    public ushort wFormatTag, nChannels;
    public uint nSamplesPerSec, nAvgBytesPerSec;
    public ushort nBlockAlign, wBitsPerSample, cbSize;
  }

  [DllImport("user32.dll")]
  public static extern short GetAsyncKeyState(int vKey);

  public static bool IsKeyDown(int vk) {
    return (GetAsyncKeyState(vk) & 0x8000) != 0;
  }

  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
  class MMDeviceEnumeratorCom {}

  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IntPtr ppDevices);
    int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppEndpoint);
  }

  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
  }

  [ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioClient {
    int Initialize(int ShareMode, uint StreamFlags, long hnsBufferDuration, long hnsPeriodicity, IntPtr pFormat, IntPtr AudioSessionGuid);
    int GetBufferSize(out uint pNumBufferFrames);
    int GetStreamLatency(out long phnsLatency);
    int GetCurrentPadding(out uint pNumPaddingFrames);
    int IsFormatSupported(int ShareMode, IntPtr pFormat, out IntPtr ppClosestMatch);
    int GetMixFormat(out IntPtr ppDeviceFormat);
    int GetDevicePeriod(out long phnsDefaultDevicePeriod, out long phnsMinimumDevicePeriod);
    int Start();
    int Stop();
    int Reset();
    int SetEventHandle(IntPtr eventHandle);
    int GetService(ref Guid riid, [MarshalAs(UnmanagedType.IUnknown)] out object ppv);
  }

  [ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioCaptureClient {
    int GetBuffer(out IntPtr ppData, out uint pNumFramesToRead, out uint pdwFlags, out ulong pu64DevicePosition, out ulong pu64QPCPosition);
    int ReleaseBuffer(uint NumFramesRead);
    int GetNextPacketSize(out uint pNumFramesInNextPacket);
  }

  public class WasapiRecorder {
    private Thread _thread;
    private volatile bool _running;
    private readonly bool _loopback;
    private readonly List<float> _monoSamples = new List<float>();
    private readonly object _lock = new object();
    private int _srcRate = 48000;
    public volatile float LastRms = 0f;
    public string LastError = "";

    public WasapiRecorder(bool loopback) {
      _loopback = loopback;
    }

    public bool IsRunning { get { return _running; } }

    public void Start() {
      if (_running) return;
      lock (_lock) { _monoSamples.Clear(); }
      LastError = "";
      _running = true;
      _thread = new Thread(CaptureLoop);
      _thread.IsBackground = true;
      _thread.SetApartmentState(ApartmentState.MTA);
      _thread.Start();
    }

    public byte[] StopAndGetPcm16k() {
      _running = false;
      if (_thread != null && _thread.IsAlive) { _thread.Join(1200); }
      return DrainPcm16k();
    }

    public byte[] DrainPcm16k() {
      float[] raw;
      int rate;
      lock (_lock) {
        if (_monoSamples.Count == 0) return new byte[0];
        raw = _monoSamples.ToArray();
        _monoSamples.Clear();
        rate = _srcRate;
      }
      return ResampleTo16kPcm(raw, rate);
    }

    public double BufferedSeconds() {
      lock (_lock) {
        return _srcRate > 0 ? (double)_monoSamples.Count / _srcRate : 0.0;
      }
    }

    public void ClearBuffer() {
      lock (_lock) { _monoSamples.Clear(); }
    }

    private void CaptureLoop() {
      IAudioClient client = null;
      IAudioCaptureClient cap = null;
      try {
        var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom());
        IMMDevice dev;
        int dataFlow = _loopback ? 0 : 1; // 0=eRender (system speakers), 1=eCapture (mic)
        int role = _loopback ? 1 : 2;     // 1=eMultimedia, 2=eCommunications
        int hr = enumerator.GetDefaultAudioEndpoint(dataFlow, role, out dev);
        if (hr != 0) {
          hr = enumerator.GetDefaultAudioEndpoint(dataFlow, 0, out dev);
        }
        if (hr != 0) { LastError = "Endpoint hr=" + hr; _running = false; return; }

        Guid iidClient = new Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2");
        object objClient;
        hr = dev.Activate(ref iidClient, 23, IntPtr.Zero, out objClient);
        if (hr != 0) { LastError = "Activate hr=" + hr; _running = false; return; }
        client = (IAudioClient)objClient;

        IntPtr fmtPtr;
        hr = client.GetMixFormat(out fmtPtr);
        if (hr != 0) { LastError = "MixFmt hr=" + hr; _running = false; return; }
        var fmt = (WAVEFORMATEX)Marshal.PtrToStructure(fmtPtr, typeof(WAVEFORMATEX));
        _srcRate = (int)fmt.nSamplesPerSec;
        int ch = Math.Max(1, (int)fmt.nChannels);
        int bits = (int)fmt.wBitsPerSample;
        bool isFloat = (bits == 32 && (fmt.wFormatTag == 3 || fmt.wFormatTag == 0xFFFE));

        uint flags = _loopback ? 0x00020000u : 0u;
        hr = client.Initialize(0, flags, 10000000, 0, fmtPtr, IntPtr.Zero);
        Marshal.FreeCoTaskMem(fmtPtr);
        if (hr != 0) { LastError = "Init hr=" + hr; _running = false; return; }

        Guid iidCap = new Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317");
        object objCap;
        hr = client.GetService(ref iidCap, out objCap);
        if (hr != 0) { LastError = "Service hr=" + hr; _running = false; return; }
        cap = (IAudioCaptureClient)objCap;

        hr = client.Start();
        if (hr != 0) { LastError = "Start hr=" + hr; _running = false; return; }

        byte[] tmp = new byte[65536];
        while (_running) {
          uint pkt = 0;
          cap.GetNextPacketSize(out pkt);
          bool gotAny = false;
          while (pkt > 0 && _running) {
            IntPtr data; uint frames; uint bFlags; ulong dp, qp;
            hr = cap.GetBuffer(out data, out frames, out bFlags, out dp, out qp);
            if (hr != 0) break;
            gotAny = true;
            int nFrames = (int)frames;
            bool silent = (bFlags & 0x2) != 0;
            double sqSum = 0.0;
            float[] chunk = new float[nFrames];
            if (!silent && nFrames > 0) {
              int byteLen = nFrames * fmt.nBlockAlign;
              if (tmp.Length < byteLen) tmp = new byte[byteLen];
              Marshal.Copy(data, tmp, 0, byteLen);
              if (isFloat) {
                for (int i = 0; i < nFrames; i++) {
                  float s = 0f;
                  int off = i * ch * 4;
                  for (int c = 0; c < ch; c++) s += BitConverter.ToSingle(tmp, off + c * 4);
                  s /= ch;
                  chunk[i] = s;
                  sqSum += s * s;
                }
              } else if (bits == 16) {
                for (int i = 0; i < nFrames; i++) {
                  float s = 0f;
                  int off = i * ch * 2;
                  for (int c = 0; c < ch; c++) s += BitConverter.ToInt16(tmp, off + c * 2) / 32768f;
                  s /= ch;
                  chunk[i] = s;
                  sqSum += s * s;
                }
              }
            }
            cap.ReleaseBuffer(frames);
            LastRms = nFrames > 0 ? (float)Math.Sqrt(sqSum / nFrames) : 0f;
            lock (_lock) {
              // Cap buffer at 18s max to keep memory tiny
              if (_monoSamples.Count < _srcRate * 18) _monoSamples.AddRange(chunk);
            }
            cap.GetNextPacketSize(out pkt);
          }
          if (!gotAny) {
            LastRms *= 0.7f;
            Thread.Sleep(15);
          }
        }
        client.Stop();
      } catch (Exception ex) {
        LastError = ex.Message;
      } finally {
        _running = false;
      }
    }

    private static byte[] ResampleTo16kPcm(float[] src, int srcRate) {
      if (src == null || src.Length == 0 || srcRate <= 0) return new byte[0];
      double ratio = (double)srcRate / 16000.0;
      int dstLen = (int)(src.Length / ratio);
      if (dstLen <= 0) return new byte[0];

      // Auto-gain normalize quiet mic/system signals gently so Windows SAPI hears clearly
      float peak = 0.001f;
      for (int i = 0; i < src.Length; i++) {
        float a = Math.Abs(src[i]);
        if (a > peak) peak = a;
      }
      float gain = (peak > 0.015f && peak < 0.75f) ? Math.Min(6.0f, 0.80f / peak) : 1.0f;

      byte[] pcm = new byte[dstLen * 2];
      for (int i = 0; i < dstLen; i++) {
        double pos = i * ratio;
        int idx = (int)pos;
        float frac = (float)(pos - idx);
        float s0 = src[Math.Min(idx, src.Length - 1)];
        float s1 = src[Math.Min(idx + 1, src.Length - 1)];
        float v = (s0 + (s1 - s0) * frac) * gain;
        if (v > 1f) v = 1f; else if (v < -1f) v = -1f;
        short iv = (short)(v * 32767f);
        pcm[i * 2]     = (byte)(iv & 0xFF);
        pcm[i * 2 + 1] = (byte)((iv >> 8) & 0xFF);
      }
      return pcm;
    }
  }
}
'@
Add-Type -TypeDefinition $csCode

# ---- Windows Native TTS Engine (WinRT OneCore Voices + SAPI Fallback) ----
$script:winrtTtsReady = $false
$script:winrtSynth    = $null
$script:sapiSynth     = $null
$script:ttsPlayer     = $null
$script:ttsStopAt     = [DateTime]::MinValue

try {
  [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType=WindowsRuntime] | Out-Null
  [void][System.Reflection.Assembly]::LoadWithPartialName('System.Runtime.WindowsRuntime')
  $script:winrtSynth = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
  $script:winrtTtsReady = $true
  VLog 'WinRT OneCore TTS ready'
} catch {
  VLog "WinRT TTS init fallback to SAPI: $($_.Exception.Message)"
}
try {
  $script:sapiSynth = New-Object System.Speech.Synthesis.SpeechSynthesizer
  $script:sapiSynth.Rate = 1
  $script:sapiSynth.Volume = 92
} catch {}

function Await-WinRtOp($op, [Type]$resultType) {
  $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
  } | Select-Object -First 1)
  $task = $asTaskGeneric.MakeGenericMethod($resultType).Invoke($null, @($op))
  if ($task.Wait(8000)) { return $task.Result }
  return $null
}

function Stop-TtsNow {
  try { if ($null -ne $script:ttsPlayer) { $script:ttsPlayer.Stop(); $script:ttsPlayer.Dispose(); $script:ttsPlayer = $null } } catch {}
  try { if ($null -ne $script:sapiSynth) { $script:sapiSynth.SpeakAsyncCancelAll() } } catch {}
  $script:ttsStopAt = [DateTime]::UtcNow.AddMilliseconds(300)
}

function Speak-Text([string]$text, [string]$voiceKey) {
  if ([string]::IsNullOrWhiteSpace($text)) { return }
  $clean = ($text -replace '[\*`#\[\]<>]', ' ' -replace '\s+', ' ').Trim()
  if ($clean.Length -eq 0) { return }
  if ($clean.Length -gt 240) { $clean = $clean.Substring(0, 240) }
  Stop-TtsNow

  # Estimate speech duration (~175ms per char + 0.9s guard) to block system-audio echo loop!
  $estSec = [Math]::Min(35.0, [Math]::Max(1.6, $clean.Length * 0.19 + 0.9))
  $script:ttsStopAt = [DateTime]::UtcNow.AddSeconds($estSec)
  Write-Safe $speakTsFile ([DateTime]::UtcNow.AddSeconds($estSec).Ticks.ToString())

  if ($script:winrtTtsReady -and $null -ne $script:winrtSynth) {
    try {
      $want = switch ($voiceKey) {
        'kangkang' { 'Kangkang' }
        'huihui'   { 'Huihui' }
        default    { 'Yaoyao' }
      }
      $v = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices | Where-Object { $_.DisplayName -like "*$want*" } | Select-Object -First 1
      if ($null -eq $v) { $v = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices | Where-Object { $_.Language -like 'zh-*' } | Select-Object -First 1 }
      if ($null -ne $v) { $script:winrtSynth.Voice = $v }
      $stream = Await-WinRtOp ($script:winrtSynth.SynthesizeTextToStreamAsync($clean)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
      if ($null -ne $stream) {
        $netStream = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($stream)
        $ms = New-Object System.IO.MemoryStream
        $netStream.CopyTo($ms)
        $netStream.Dispose(); $stream.Dispose()
        $ms.Position = 0
        $script:ttsPlayer = New-Object System.Media.SoundPlayer($ms)
        $script:ttsPlayer.Play()
        VLog "TTS(WinRT/$want): $clean"
        return
      }
    } catch {
      VLog "ERR WinRT TTS: $($_.Exception.Message)"
    }
  }
  if ($null -ne $script:sapiSynth) {
    try {
      $script:sapiSynth.SpeakAsync($clean) | Out-Null
      VLog "TTS(SAPI): $clean"
    } catch {}
  }
}

# ---- Windows Native SAPI zh-CN Offline Recognizer (for 16kHz PCM from Mic or System Loopback) ----
$script:sapiRec = $null
try {
  $script:sapiRec = New-Object System.Speech.Recognition.SpeechRecognitionEngine([System.Globalization.CultureInfo]::GetCultureInfo('zh-CN'))
  $script:sapiRec.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
  VLog "SAPI STT ready: $($script:sapiRec.RecognizerInfo.Name)"
} catch {
  VLog "ERR SAPI STT init: $($_.Exception.Message)"
}

function Recognize-Pcm16k([byte[]]$pcm, [double]$minConf = 0.25) {
  if ($null -eq $script:sapiRec -or $null -eq $pcm -or $pcm.Length -lt 4800) { return '' }
  $ms = $null
  try {
    # Pad 250ms silence head & tail so SAPI never clips first/last syllable
    $pad = New-Object byte[] 8000
    $ms = New-Object System.IO.MemoryStream
    $ms.Write($pad, 0, $pad.Length)
    $ms.Write($pcm, 0, $pcm.Length)
    $ms.Write($pad, 0, $pad.Length)
    $ms.Position = 0
    $fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(16000, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)
    $script:sapiRec.SetInputToAudioStream($ms, $fmt)

    $parts = New-Object System.Collections.ArrayList
    while ($true) {
      $res = $script:sapiRec.Recognize([TimeSpan]::FromSeconds(4))
      if ($null -eq $res) { break }
      if ($res.Text -and $res.Confidence -ge $minConf) {
        [void]$parts.Add($res.Text.Trim())
      }
    }
    $script:sapiRec.SetInputToNull()
    return (($parts -join ' ').Trim())
  } catch {
    VLog "ERR Recognize: $($_.Exception.Message)"
    try { $script:sapiRec.SetInputToNull() } catch {}
    if ($parts -and $parts.Count -gt 0) { return (($parts -join ' ').Trim()) }
    return ''
  } finally {
    if ($ms) { $ms.Dispose() }
  }
}

# ---- Config Loader ----
function Read-VoiceCfg {
  $res = [pscustomobject]@{ ttsEnabled = $false; ttsVoice = 'yaoyao'; micEnabled = $true; micHotkey = 'rctrl'; sysAudioEnabled = $false }
  if (Test-Path $cfgFile) {
    try {
      $raw = Read-Safe $cfgFile
      if ($raw) {
        $j = $raw | ConvertFrom-Json
        if ($null -ne $j.ttsEnabled)      { $res.ttsEnabled      = [bool]$j.ttsEnabled }
        if ($j.ttsVoice)                  { $res.ttsVoice        = [string]$j.ttsVoice }
        if ($null -ne $j.micEnabled)      { $res.micEnabled      = [bool]$j.micEnabled }
        if ($j.micHotkey)                 { $res.micHotkey       = [string]$j.micHotkey }
        if ($null -ne $j.sysAudioEnabled) { $res.sysAudioEnabled = [bool]$j.sysAudioEnabled }
      }
    } catch {}
  }
  return $res
}

function Is-PttHotkeyDown([string]$hk) {
  switch ($hk) {
    'f4'   { return [NativeWasapiAudio]::IsKeyDown(0x73) } # VK_F4
    'altv' { return ([NativeWasapiAudio]::IsKeyDown(0x12) -and [NativeWasapiAudio]::IsKeyDown(0x56)) } # Alt+V
    default { return [NativeWasapiAudio]::IsKeyDown(0xA3) } # VK_RCONTROL (Right Ctrl)
  }
}

# ---- Recorders & State ----
$micRec = New-Object NativeWasapiAudio+WasapiRecorder($false)
$sysRec = New-Object NativeWasapiAudio+WasapiRecorder($true)

$cfg = Read-VoiceCfg
$lastCfgTick  = if (Test-Path $cfgFile)  { (Get-Item $cfgFile).LastWriteTimeUtc.Ticks } else { 0 }
$lastBubTick  = if (Test-Path $bubFile)  { (Get-Item $bubFile).LastWriteTimeUtc.Ticks } else { 0 }
$lastCmdTick  = if (Test-Path $voiceCmd) { (Get-Item $voiceCmd).LastWriteTimeUtc.Ticks } else { 0 }

$micActiveByKey = $false
$micActiveByUi  = $false
$micStartAt     = [DateTime]::MinValue
$sysVoiceActive = $false
$sysLastLoudAt  = [DateTime]::MinValue
$sysSegStartAt  = [DateTime]::MinValue
$sysHistory     = New-Object System.Collections.ArrayList

function Push-SysAudioLine([string]$txt) {
  if ([string]::IsNullOrWhiteSpace($txt) -or $txt.Length -lt 2) { return }
  $ts = (Get-Date).ToString('HH:mm:ss')
  [void]$sysHistory.Add("[$ts] $txt")
  while ($sysHistory.Count -gt 6) { $sysHistory.RemoveAt(0) }
  Write-Safe $sysAudioLog ($sysHistory -join "`r`n")
  VLog "SYS_STT: $txt"
}

function Start-MicCapture([string]$source) {
  if ($micRec.IsRunning) { return }
  Stop-TtsNow
  $micRec.Start()
  $script:micStartAt = [DateTime]::UtcNow
  Write-Safe $voiceState "recording|$source"
  VLog "MIC start ($source)"
}

function Finish-MicCapture {
  if (-not $micRec.IsRunning) { Write-Safe $voiceState ''; return }
  $dur = ([DateTime]::UtcNow - $script:micStartAt).TotalMilliseconds
  $pcm = $micRec.StopAndGetPcm16k()
  if ($dur -lt 220 -or $pcm.Length -lt 4800) {
    Write-Safe $voiceState 'short'
    VLog "MIC too short (${dur}ms)"
    Start-Sleep -Milliseconds 120
    Write-Safe $voiceState ''
    return
  }
  Write-Safe $voiceState 'recognizing'
  $text = Recognize-Pcm16k $pcm 0.22
  if ($text.Length -gt 0) {
    VLog "MIC_STT (${dur}ms): $text"
    try { [IO.File]::AppendAllText($inboxFile, "$text`r`n", $utf8) } catch {}
    Write-Safe $voiceState "done|$text"
  } else {
    VLog "MIC_STT empty (${dur}ms, pcm=$($pcm.Length), err=$($micRec.LastError))"
    Write-Safe $voiceState 'empty'
  }
}

# ---- Main 45ms Event Loop ----
$shouldExit = $false
try {
  while (-not $shouldExit) {
    # 1. Reload config changes live
    if (Test-Path $cfgFile) {
      try {
        $ct = (Get-Item $cfgFile).LastWriteTimeUtc.Ticks
        if ($ct -ne $lastCfgTick) {
          $lastCfgTick = $ct
          $cfg = Read-VoiceCfg
          VLog "cfg reload tts=$($cfg.ttsEnabled)/$($cfg.ttsVoice) mic=$($cfg.micEnabled)/$($cfg.micHotkey) sys=$($cfg.sysAudioEnabled)"
        }
      } catch {}
    }

    $isPaused = Test-Path $pauseFile

    # 2. Check UI voice commands (mic_start / mic_stop / tts_test / tts_stop / stop)
    if (Test-Path $voiceCmd) {
      try {
        $cmt = (Get-Item $voiceCmd).LastWriteTimeUtc.Ticks
        if ($cmt -ne $lastCmdTick) {
          $lastCmdTick = $cmt
          $rawCmd = (Read-Safe $voiceCmd).Trim()
          $parts = $rawCmd -split '\|', 3
          if ($parts.Count -ge 2) {
            switch ($parts[1]) {
              'mic_start' {
                if ($cfg.micEnabled -and (-not $isPaused)) {
                  $micActiveByUi = $true
                  Start-MicCapture 'btn'
                }
              }
              'mic_stop' {
                if ($micActiveByUi) {
                  $micActiveByUi = $false
                  Finish-MicCapture
                }
              }
              'tts_test' {
                $sample = if ($parts.Count -ge 3 -and $parts[2]) { $parts[2] } else { '你好，ClaudePet 语音播报已就绪。' }
                Speak-Text $sample $cfg.ttsVoice
              }
              'tts_stop' { Stop-TtsNow }
              'stop'     { $shouldExit = $true }
            }
          }
        }
      } catch {}
    }

    # 3. Poll bubble.txt for automatic TTS playback of Claude's replies
    if (Test-Path $bubFile) {
      try {
        $bt = (Get-Item $bubFile).LastWriteTimeUtc.Ticks
        if ($bt -ne $lastBubTick) {
          $lastBubTick = $bt
          $isDnd = Test-Path (Join-Path $lv 'dnd.flag')
          if ($cfg.ttsEnabled -and (-not $isPaused) -and (-not $isDnd) -and (-not $micRec.IsRunning)) {
            $btxt = (Read-Safe $bubFile).Trim()
            if ($btxt.Length -gt 0) { Speak-Text $btxt $cfg.ttsVoice }
          }
        }
      } catch {}
    }

    # 4. Global Push-to-Talk Hotkey polling (hold to speak, release to transcribe & send!)
    if ($cfg.micEnabled -and (-not $isPaused) -and (-not $micActiveByUi)) {
      $keyDown = Is-PttHotkeyDown $cfg.micHotkey
      if ($keyDown -and (-not $micActiveByKey)) {
        $micActiveByKey = $true
        Start-MicCapture 'key'
      } elseif ((-not $keyDown) -and $micActiveByKey) {
        $micActiveByKey = $false
        Finish-MicCapture
      } elseif ($micActiveByKey -and (([DateTime]::UtcNow - $script:micStartAt).TotalSeconds -ge 15)) {
        $micActiveByKey = $false
        Finish-MicCapture
      }
    } elseif ($micActiveByKey) {
      $micActiveByKey = $false
      Finish-MicCapture
    }

    # 5. System Audio Loopback STT (WASAPI Loopback + VAD + Echo Guard)
    $wantSys = ($cfg.sysAudioEnabled -and (-not $isPaused))
    if ($wantSys -and (-not $sysRec.IsRunning)) {
      $sysRec.Start()
      $sysVoiceActive = $false
      VLog 'SYS loopback started'
    } elseif ((-not $wantSys) -and $sysRec.IsRunning) {
      $null = $sysRec.StopAndGetPcm16k()
      $sysVoiceActive = $false
      VLog 'SYS loopback stopped'
    }

    if ($sysRec.IsRunning) {
      $nowUtc = [DateTime]::UtcNow
      # Echo guard: ignore system audio while TTS is speaking or user is recording mic!
      if ($nowUtc -lt $script:ttsStopAt -or $micRec.IsRunning) {
        $sysRec.ClearBuffer()
        $sysVoiceActive = $false
      } else {
        $rms = $sysRec.LastRms
        if ($rms -gt 0.014) {
          if (-not $sysVoiceActive) {
            $sysVoiceActive = $true
            $sysSegStartAt = $nowUtc
          }
          $sysLastLoudAt = $nowUtc
        }

        if ($sysVoiceActive) {
          $segDur = ($nowUtc - $sysSegStartAt).TotalSeconds
          $silDur = ($nowUtc - $sysLastLoudAt).TotalSeconds
          # Segment ends on 0.65s pause (if >= 1.1s long) OR at 6.5s max chunk
          if (($silDur -ge 0.65 -and $segDur -ge 1.1) -or $segDur -ge 6.5) {
            $pcm = $sysRec.DrainPcm16k()
            $sysVoiceActive = $false
            if ($pcm.Length -ge 16000) {
              $st = Recognize-Pcm16k $pcm 0.34
              if ($st.Length -ge 2) { Push-SysAudioLine $st }
            }
          }
        } elseif ($sysRec.BufferedSeconds() -gt 1.2) {
          # Discard pure ambient silence so buffer stays lean
          $sysRec.ClearBuffer()
        }
      }
    }

    Start-Sleep -Milliseconds 45
  }
} finally {
  Stop-TtsNow
  try { if ($micRec.IsRunning) { $null = $micRec.StopAndGetPcm16k() } } catch {}
  try { if ($sysRec.IsRunning) { $null = $sysRec.StopAndGetPcm16k() } } catch {}
  try { if ($script:sapiRec)   { $script:sapiRec.Dispose() } } catch {}
  try { if ($script:sapiSynth) { $script:sapiSynth.Dispose() } } catch {}
  Write-Safe $voiceState ''
  VLog 'voice-service exited'
}
