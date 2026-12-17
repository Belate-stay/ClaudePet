#!/usr/bin/env node
'use strict';

// Thin npm launcher shim: delegates everything to the sibling claudepet.ps1 (Windows PowerShell 5.1).
const { spawnSync } = require('child_process');
const path = require('path');

if (process.platform !== 'win32') {
  console.error('[claudepet] ClaudePet only supports Windows 10/11.');
  process.exit(1);
}

const script = path.join(__dirname, 'claudepet.ps1');
const result = spawnSync(
  'powershell.exe',
  ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, ...process.argv.slice(2)],
  { stdio: 'inherit' }
);

if (result.error) {
  console.error('[claudepet] failed to launch powershell.exe:', result.error.message);
  process.exit(1);
}
process.exit(result.status === null ? 1 : result.status);
