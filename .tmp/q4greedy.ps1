# q4greedy.ps1 - one offline greedy run on the Qwen4-35B-A3B pack, no server.
# Loads the model, so serving must be down: it refuses while any basalt is running.
#   q4greedy.bat                 expert-cache 0 (the CPU expert path)
#   q4greedy.bat -Cache 2048     a VRAM expert tier, the serving-like arm
#   q4greedy.bat -DryRun         checks the preconditions, loads nothing
$Cache = '0'
$Spec = 2
$MaxNew = 32
$NoProf = $false
for ($i = 0; $i -lt $args.Count; $i++) {
    switch ($args[$i]) {
        '-Cache' { $Cache = $args[++$i] }
        '-Spec' { $Spec = $args[++$i] }
        '-MaxNew' { $MaxNew = $args[++$i] }
        '-NoProf' { $NoProf = $true }
        '-DryRun' { $DryRun = $true }
        default { "unknown flag: $($args[$i])"; exit 2 }
    }
}
$ErrorActionPreference = 'Continue'
function Say($m) { "[$(Get-Date -Format 'HH:mm:ss')] $m" }
$root = 'D:\study\ai\adamant'
$exp = 'D:\study\ai\adamant-exp'
$bin = "$root\..\adamant-a3b\bin\Release\basalt.exe"
$pack = "$root\models\Qwen4-35B-A3B-KO-Gate-Q8_0.basalt"
$prof = "$root\data\profiles\qwen4exp-40x256.prof"
$ids = "$exp\a3b-prompt-ids.ids"
$tdir = "$exp\tok-a3b"
$dec = "$exp\a3b-decode.py"
$py = "$root\.venv\Scripts\python.exe"
foreach ($f in @($bin, $pack, $prof, $ids, $tdir, $dec, $py)) {
    if (-not (Test-Path -LiteralPath $f)) { Say "missing: $f"; exit 1 }
}
$running = @(Get-Process -Name basalt* -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
    Say "basalt is running (PID $($running.Id -join ',')) - take serving down first"
    if (-not $DryRun) { exit 1 }
    Say 'dry-run: continuing past the running engine, it loads nothing'
}
$freeGB = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1)
Say "free RAM $freeGB GB"
if (-not $DryRun -and $freeGB -lt 45) { Say 'under 45 GB free - the pack needs ~35 GB; free RAM first'; exit 1 }
Say "arm: spec $Spec expert-cache $Cache$(if ($NoProf) { ', no expert profile (CPU experts)' }), $MaxNew greedy tokens"
if ($DryRun) { Say 'dry-run: preconditions OK, nothing loaded'; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = "$exp\measure\$stamp-q4greedy"
New-Item -ItemType Directory -Force -Path $out | Out-Null
Say "output: $out"
$flags = @('--model', $pack, '--tokens-file', $ids, '--max-new', "$MaxNew",
           '--prefill', '32768', '--greedy', '--spec', "$Spec", '--expert-cache', "$Cache")
if (-not $NoProf) { $flags += @('--expert-profile', $prof) }
$t0 = Get-Date
Push-Location $root
& $bin @flags 1> "$out\run.out" 2> "$out\run.log"
$code = $LASTEXITCODE
Pop-Location
Say "engine exit $code after $([math]::Round((Get-Date).Subtract($t0).TotalSeconds, 1))s"

$line = (Get-Content "$out\run.out" -ErrorAction SilentlyContinue |
         Select-String -Pattern '^output\s*:' | Select-Object -First 1).Line
if (-not $line) {
    Say 'no output line - last engine log lines:'
    Get-Content "$out\run.log" -Tail 6 -ErrorAction SilentlyContinue | ForEach-Object { Say "  $_" }
    exit 1
}
($line -replace '^output\s*:', '').Trim() | Set-Content "$out\gen.ids"
& $py $dec "$root" "$tdir" "$out\gen.ids" 2>&1 | Select-Object -First 2
Say 'engine lines of interest:'
Get-Content "$out\run.log" | Select-String -Pattern 'tail is off|layer \d+: gate|verify:|error|degenerate|repeated' |
    Select-Object -First 8 | ForEach-Object { Say "  $_" }
Say "decoded text: $out\gen.txt (utf-8)"
