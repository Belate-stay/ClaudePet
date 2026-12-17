# ClaudePet installer for the GitHub Release zip (no admin required, no desktop shortcuts).
# Usage:
#   .\install.ps1                 # download latest Release from GitHub and install
#   .\install.ps1 -Version 0.23.2 # install a specific version
#   .\install.ps1 -ZipPath .\ClaudePet.zip  # install from a local zip
param(
  [string]$Version = 'latest',
  [string]$ZipPath = ''
)

$ErrorActionPreference = 'Stop'
$repo    = 'Belate-stay/ClaudePet'
$homeDir = if ($env:CLAUDEPET_HOME) { $env:CLAUDEPET_HOME } else { Join-Path $env:LOCALAPPDATA 'ClaudePet' }
$tmp     = Join-Path $env:TEMP ('claudepet-install-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

try {
  if (-not $ZipPath) {
    $url = if ($Version -eq 'latest') {
      "https://github.com/$repo/releases/latest/download/ClaudePet.zip"
    } else {
      "https://github.com/$repo/releases/download/v$Version/ClaudePet.zip"
    }
    $ZipPath = Join-Path $tmp 'ClaudePet.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Write-Host "[claudepet] downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $ZipPath -UseBasicParsing
  }

  Expand-Archive -Path $ZipPath -DestinationPath $tmp -Force
  Get-ChildItem -Path $tmp -Recurse -File | ForEach-Object {
    try { Unblock-File -FilePath $_.FullName -ErrorAction SilentlyContinue } catch {}
  }

  $srcRoot = $tmp
  if (-not (Test-Path (Join-Path $srcRoot 'runtime\start-bubble.ps1'))) {
    $nested = Join-Path $tmp 'ClaudePet'
    if (Test-Path (Join-Path $nested 'runtime\start-bubble.ps1')) { $srcRoot = $nested }
  }
  if (-not (Test-Path (Join-Path $srcRoot 'runtime\start-bubble.ps1'))) {
    throw 'Invalid package: runtime\start-bubble.ps1 not found inside the zip.'
  }

  New-Item -ItemType Directory -Force -Path $homeDir | Out-Null
  New-Item -ItemType Directory -Force -Path (Join-Path $homeDir 'bin') | Out-Null

  $rtSrc = Join-Path $srcRoot 'runtime'
  foreach ($f in Get-ChildItem $rtSrc -Recurse -File) {
    $rel = $f.FullName.Substring($rtSrc.Length).TrimStart('\')
    $dst = Join-Path $homeDir $rel
    $parent = Split-Path $dst -Parent
    if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    Copy-Item -LiteralPath $f.FullName -Destination $dst -Force
  }
  foreach ($b in @('claudepet.ps1', 'claudepet.cmd')) {
    $bp = Join-Path $srcRoot "bin\$b"
    if (Test-Path -LiteralPath $bp) { Copy-Item -LiteralPath $bp -Destination (Join-Path $homeDir "bin\$b") -Force }
  }
  Get-ChildItem -Path $homeDir -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
    try { Unblock-File -FilePath $_.FullName -ErrorAction SilentlyContinue } catch {}
  }

  $binDir = Join-Path $homeDir 'bin'
  $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
  if (-not $userPath) { $userPath = '' }
  if (($userPath -split ';') -notcontains $binDir) {
    $newPath = if ($userPath) { $userPath.TrimEnd(';') + ';' + $binDir } else { $binDir }
    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    Write-Host "[claudepet] added $binDir to your user PATH (open a new terminal to run 'claudepet')"
  }

  Write-Host "[claudepet] installed to $homeDir"
  Write-Host "[claudepet] next: claudepet doctor    then: claudepet"
} finally {
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
