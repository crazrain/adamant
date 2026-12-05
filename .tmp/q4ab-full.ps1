# q4ab-full.ps1 - one run of the spec A/B: for each pair, start serving, run the chat battery, stop serving.
# The operator runs this; it starts and stops only the engines it names, and refuses to touch a server
# that is already serving. Qwen4 page-locks ~34 GB, so each phase also waits for free RAM before starting.
#   q4ab-full.bat                          the default pair: a3btail at spec 0, then a3btail at spec 8
#   q4ab-full.bat tail-spec0 tail-spec8    the same, named
#   q4ab-full.bat -DryRun                  the plan, nothing started
param([string[]]$Pairs = @('tail-spec0','tail-spec8'), [switch]$DryRun)
$ErrorActionPreference = 'Continue'
function Say($m) { "[$(Get-Date -Format 'HH:mm:ss')] $m" }

$root = 'D:\study\ai\adamant'
$exp  = 'D:\study\ai\adamant-exp'
$py   = "$root\.venv\Scripts\python.exe"
$base = 'http://127.0.0.1:8080'

# name -> engine binary + config, both under $root
$table = @{
  'tail-spec0'    = @{ engine = 'bin\basalt.a3btail.exe';   config = 'qwen4-35b-a3b-tail-spec0.config' }
  'tail-spec8'    = @{ engine = 'bin\basalt.a3btail.exe';   config = 'qwen4-35b-a3b-tail.config' }
  'tail-spec8-greedy' = @{ engine = 'bin\basalt.a3btail.exe'; config = 'qwen4-35b-a3b-tail.config'; temp = 0 }
  'tail-spec0-greedy' = @{ engine = 'bin\basalt.a3btail.exe'; config = 'qwen4-35b-a3b-tail-spec0.config'; temp = 0 }
  'tail-spec8-nog' = @{ engine = 'bin\basalt.a3btail.exe';  config = 'qwen4-35b-a3b-tail-nog.config' }
  'tail-spec8-nog-greedy' = @{ engine = 'bin\basalt.a3btail.exe'; config = 'qwen4-35b-a3b-tail-nog.config'; temp = 0 }
  'tail-spec0-nog' = @{ engine = 'bin\basalt.a3btail.exe';  config = 'qwen4-35b-a3b-tail-spec0-nog.config' }
  'a3b-spec0'     = @{ engine = 'bin\basalt.a3b.exe';       config = 'qwen4-35b-a3b-q8.config' }
}
$need = @($Pairs | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$unknown = @($need | Where-Object { -not $table.ContainsKey($_) })
if ($unknown.Count) { Say "unknown pair(s): $($unknown -join ',') - known: $($table.Keys -join ', ')"; exit 1 }
foreach ($p in $need) {
    $e = Join-Path $root $table[$p].engine
    $c = Join-Path $root $table[$p].config
    if (-not (Test-Path $e)) { Say "missing engine $e"; exit 1 }
    if (-not (Test-Path $c)) { Say "missing config $c"; exit 1 }
}

function Serving {
    @(Get-CimInstance Win32_Process -Filter "name='python.exe'" | Where-Object { $_.CommandLine -match 'serve\.server' })
}
function Engines { @(Get-Process basalt* -ErrorAction SilentlyContinue) }
function FreeRamGB { [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1) }

Say "pairs: $($need -join ' -> ')"
foreach ($p in $need) {
    $md5 = (Get-FileHash -Algorithm MD5 (Join-Path $root $table[$p].engine)).Hash.ToLower()
    Say ("  {0}: {1} md5 {2} config {3}" -f $p, $table[$p].engine, $md5, $table[$p].config)
}
Say "free RAM now: $(FreeRamGB) GB"
if ($DryRun) { Say 'dry-run: nothing is started'; exit 0 }

# Refuse to start on top of a running server: that server is the operator's, not ours to stop.
$s0 = Serving; $e0 = Engines
if ($s0.Count -or $e0.Count) {
    Say "already serving (python serve.server $($s0.Count), basalt $(@($e0 | ForEach-Object { $_.ProcessName }) -join ',')) - take it down first"
    exit 1
}

$run = "$exp\measure\$(Get-Date -Format 'yyyyMMdd-HHmmss')-q4ab-full"
New-Item -ItemType Directory -Force $run | Out-Null
Say "output: $run"

foreach ($p in $need) {
    $engine = Join-Path $root $table[$p].engine
    $config = $table[$p].config
    Say "=== phase $p"

    $free = FreeRamGB
    $waited = 0
    while ($free -lt 40 -and $waited -lt 180) { Say "free RAM $free GB is under 40, waiting"; Start-Sleep -Seconds 10; $waited += 10; $free = FreeRamGB }
    if ($free -lt 40) { Say "free RAM $free GB is still under 40 - take the other serving down; not starting $p"; exit 1 }
    Say "free RAM $free GB"

    $proc = Start-Process -FilePath $py -ArgumentList @('-m','serve.server','--engine-bin',$engine,'--config',$config) `
        -WorkingDirectory $root -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$run\$p.out.log" -RedirectStandardError "$run\$p.err.log"
    Say "started python PID $($proc.Id); waiting for /health"

    $ready = $false
    $deadline = (Get-Date).AddMinutes(8)
    while ((Get-Date) -lt $deadline) {
        if ($proc.HasExited) { Say "python exited early (code $($proc.ExitCode)) - see $p.err.log"; break }
        try { Invoke-WebRequest -UseBasicParsing "$base/health" -TimeoutSec 3 | Out-Null; $ready = $true; break } catch { Start-Sleep -Seconds 5 }
    }
    if (-not $ready) {
        Say "TIMEOUT waiting for /health - see $p.err.log; stopping what we started"
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 5
        continue
    }
    $who = @(Get-Process basalt* -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessName }) -join ','
    Say "READY on :8080 (engine: $who)"

    $batt = & "$exp\q4spec-ab.ps1" -Label $p -Temp $(if ($null -eq $table[$p].temp) { 1.0 } else { $table[$p].temp })
    $batt | ForEach-Object { Say "  $_" }
    $found = @($batt | Select-String -Pattern 'output: ')
    if ($found.Count) {
        $bdir = ($found[0].Line -replace '^.*output: ', '')
        "$p`t$bdir" | Add-Content "$run\phases.txt"
        Say "battery output: $bdir"
    }

    Say "stopping python PID $($proc.Id)"
    Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    $gone = $false; $w = 0
    while (-not $gone -and $w -lt 120) {
        Start-Sleep -Seconds 5; $w += 5
        $left = @(Get-Process basalt* -ErrorAction SilentlyContinue)
        if ($left.Count -eq 0 -and (Serving).Count -eq 0) { $gone = $true }
        else { Say "  still up: basalt $(@($left | ForEach-Object { $_.ProcessName }) -join ',') - waiting" }
    }
    if (-not $gone) { Say "engine still up after 120s - stopping it by name"; Get-Process basalt* -ErrorAction SilentlyContinue | Stop-Process -Force }
    Say "phase $p done, free RAM $(FreeRamGB) GB"
}

Say 'all phases done'
if (Test-Path "$run\phases.txt") { Get-Content "$run\phases.txt" | ForEach-Object { Say "  battery: $_" } }
Say "server logs: $run\<phase>.out.log / .err.log"
