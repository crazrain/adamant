# serve-engine.ps1 - start the serving stack on an arbitrary engine binary (item gates: basalt.cN.exe).
# Usage: serve-engine.bat <engineExePath>   (the thin per-item bats pass their own path)
# Take serving down first. No file swap: the server starts with --engine-bin pointed at the given exe,
# so the normal start afterwards restores the old engine. --dry-run checks preconditions and prints only.
$DryRun = $args -contains '--dry-run' -or $args -contains '-DryRun'
$ErrorActionPreference = 'Continue'
function Say($m) { "[$(Get-Date -Format 'HH:mm:ss')] $m" }
$engine = @($args | Where-Object { $_ -notmatch '^-D' -and $_ -notmatch '^-d' })
if ($engine.Count -lt 1) { Say 'usage: serve-engine.bat <engineExePath> [--dry-run]'; exit 1 }
$engine = $engine[0]
if (-not (Test-Path $engine)) { Say "missing engine: $engine"; exit 1 }
$root = 'D:\study\ai\adamant'
$exp = 'D:\study\ai\adamant-exp'
$py = "$root\.venv\Scripts\python.exe"
$config = "$root\iq3_xxs_config.json"
$tag = [IO.Path]::GetFileNameWithoutExtension($engine)   # basalt.c1 -> basalt.c1
$md5 = (Get-FileHash -Algorithm MD5 $engine).Hash.ToLower()
Say "engine $engine md5 $md5"

$serving = @(Get-CimInstance Win32_Process -Filter "name='python.exe'" | Where-Object { $_.CommandLine -match 'serve\.server' })
$engines = @(Get-Process -Name basalt* -ErrorAction SilentlyContinue)
if ($serving.Count -gt 0 -or $engines.Count -gt 0) {
    Say "still serving (python serve.server $($serving.Count), basalt $($engines.Count)) - take serving down first"
    if (-not $DryRun) { exit 1 }
}
Say "dry-run: would start $py -m serve.server --engine-bin $engine --config $config (cwd $root)"
if ($DryRun) { Say 'dry-run: preconditions checked, nothing started'; exit 0 }

$log = "$exp\measure\serve-$tag"
New-Item -ItemType Directory -Force "$exp\measure" | Out-Null
$proc = Start-Process -FilePath $py -ArgumentList @('-m','serve.server','--engine-bin',$engine,'--config',$config) `
    -WorkingDirectory $root -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput "$log.out.log" -RedirectStandardError "$log.err.log"
Say "started python PID $($proc.Id); waiting for /health (model load takes a while)"

$ready = $false
$deadline = (Get-Date).AddMinutes(8)
while ((Get-Date) -lt $deadline) {
    try {
        Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:8080/health' -TimeoutSec 3 | Out-Null
        $ready = $true; break
    } catch { Start-Sleep -Seconds 5 }
}
if (-not $ready) { Say "TIMEOUT waiting for /health - see serve-$tag.err.log"; exit 1 }

Say "READY on :8080 with $tag (md5 $md5)"
"$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') READY $tag md5=$md5 python=$($proc.Id)" | Set-Content "$exp\measure\serve-$tag-ready.txt"
Say 'run the bench now; afterwards take serving down and start it the normal way'
