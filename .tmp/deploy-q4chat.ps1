# deploy-q4chat.ps1 - put the Qwen4 chat protocol into the serving tree (files only: no build).
# The serving tree predates the Qwen/Qwen4 dialect split: every qwen4exp pack (Qwen3.8 and Qwen4)
# renders with one dialect, so a Qwen4 pack gets Qwen3.8's prompt framing.
# Staged files: D:\study\ai\adamant-exp\q4chat\serve\...  Run, then start serving.
$ErrorActionPreference = 'Stop'
$root  = 'D:\study\ai\adamant'
$stage = 'D:\study\ai\adamant-exp\q4chat'
$stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = "D:\study\ai\adamant-exp\serve-backup-$stamp"
$files = @(
    'serve/engine/modelfile.py', 'serve/frontend.py', 'serve/models/__init__.py',
    'serve/models/qwen.py', 'serve/models/qwen4.py', 'serve/models/qwen4_encoding.py',
    'serve/server.py', 'serve/service.py',
    'serve/tests/test_parallel.py', 'serve/tests/test_qwen4_dialect.py',
    'serve/tests/test_qwen4_encoder.py', 'serve/tests/fixtures/qwen4_golden.json'
)
$remove = 'serve/models/qwen4exp.py'
$hashes = @{
    'serve/engine/modelfile.py' = '1566da8bc944113fbf2bc9544b16d730';
    'serve/frontend.py' = '6d886f1e1f7e30902becf6b904337cdc';
    'serve/models/__init__.py' = '6d748b38e5973cd3434c4009d392bcc5';
    'serve/models/qwen.py' = 'b25164a98eb7048f01721f7a2a588b64';
    'serve/models/qwen4.py' = 'e3673459f2070a140cabc77fcf3e53c9';
    'serve/models/qwen4_encoding.py' = '94f4cef77b23d3df16127e361011e76c';
    'serve/server.py' = '3002cdcf1c4305dcc62550f542794b3d';
    'serve/service.py' = '3c69d12f07a33a6ec2917dcb20178d25';
    'serve/tests/test_parallel.py' = '1113cbca9545031b3c617130ff5d4eec';
    'serve/tests/test_qwen4_dialect.py' = 'bc27ceb7a60515ec3728d92aa3124b2b';
    'serve/tests/test_qwen4_encoder.py' = '681dc29eeee41203567ab45550c5e092';
    'serve/tests/fixtures/qwen4_golden.json' = '443676d094773165159ae3e8a26876ad';
}
function Win([string]$p) { return $p -replace '/', '\' }

# back up what this touches, then copy
foreach ($f in ($files + $remove)) {
    $src = Join-Path $root (Win $f)
    if (Test-Path -LiteralPath $src) {
        $dst = Join-Path $backup (Win $f)
        New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
        Copy-Item -LiteralPath $src -Destination $dst
    }
}
"serving tree: $root"
"backup:       $backup"
foreach ($f in $files) {
    $src = Join-Path $stage (Win $f)
    if (-not (Test-Path -LiteralPath $src)) { "missing staged file: $f"; exit 1 }
    $dst = Join-Path $root (Win $f)
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    Copy-Item -LiteralPath $src -Destination $dst -Force
}
$old = Join-Path $root (Win $remove)
if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force; "removed $remove" }

$bad = 0
foreach ($k in $hashes.Keys) {
    $p = Join-Path $root (Win $k)
    $h = (Get-FileHash -Algorithm MD5 -LiteralPath $p).Hash.ToLower()
    if ($h -ne $hashes[$k]) { "MISMATCH $k ($h)"; $bad = $bad + 1 }
}
if ($bad -gt 0) { "hash mismatches: $bad - the serving tree is not what was staged"; exit 1 }
"deployed $($hashes.Count) files, hashes verified"

if ($args -contains '--test') {
    Push-Location $root
    & "$root\.venv\Scripts\python.exe" -m pytest -q serve/tests/test_qwen4_dialect.py serve/tests/test_qwen4_encoder.py
    Pop-Location
}
