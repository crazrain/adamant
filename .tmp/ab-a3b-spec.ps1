# ab-a3b-spec.ps1 - greedy drafting-identity arms on the A3B pack: same prompt, same flags, only --spec moves.
# The invariant under test is upstream's own (docs/models/qwen4-35b-a3b.md): "Greedy output is bitwise the same with
# drafting on or off." A divergence between --spec 0 and --spec 8 under --greedy is an engine defect in the qwen4exp
# MTP path, not a sampling artifact. cpu2 (--expert-cache 0) is the placement control: routed experts compute on the CPU.
# Loads 34.5 GiB per run: take serving down first. --dry-run checks preconditions and prints.
$DryRun = $args -contains '--dry-run'
$eng = 'basalt.a3btail.exe'      # ab-a3b-spec.bat basalt.a3b.exe runs the same arms on another build
foreach ($a in $args) { if ($a -like 'basalt*.exe') { $eng = $a } }
$ErrorActionPreference = 'Continue'
function Say($m) { "[$(Get-Date -Format 'HH:mm:ss')] $m" }
$repo = 'D:\study\ai\adamant'
$exp  = 'D:\study\ai\adamant-exp'
$bin  = "$repo\bin\$eng"
$pack = "$repo\models\Qwen4-35B-A3B-KO-Gate-Q8_0.basalt"
$prof = "$repo\data\profiles\qwen4exp-40x256.prof"
$ids  = "$exp\a3b-prompt-ids.txt"
$tdir = "$exp\tok-a3b"
$dec  = "$exp\a3b-decode.py"
$py   = "$repo\.venv\Scripts\python.exe"
$maxNew = 128

foreach ($f in @($bin, $pack, $prof, $ids, $dec)) {
    if (-not (Test-Path -LiteralPath $f)) { "missing: $f"; if (-not $DryRun) { exit 1 } }
}
$running = @(Get-Process -Name basalt* -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
    Say "basalt is running (PID $($running.Id -join ',')) - take serving down first"
    if (-not $DryRun) { exit 1 }
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = "$exp\measure\$stamp-a3bspec"
Say "output: $out"
if ($DryRun) {
    Say 'dry-run: preconditions OK'
    Say "engine $bin md5 $((Get-FileHash -Algorithm MD5 $bin).Hash.ToLower())"
    Say 'arms: spec0, spec8, spec2 (identity), cpu2 (placement control)'
    exit 0
}

New-Item -ItemType Directory -Force -Path $out | Out-Null
Copy-Item (Get-Command $bin).Source "$out\engine.copy" -ErrorAction SilentlyContinue
Say "engine $eng md5 $((Get-FileHash -Algorithm MD5 $bin).Hash.ToLower())"
$arms = @(
    @{n = 'spec0';    spec = '0'; extra = @()},
    @{n = 'spec8';    spec = '8'; extra = @()},
    @{n = 'spec2';    spec = '2'; extra = @()},
    @{n = 'cpu2';     spec = '2'; extra = @('--expert-cache', '0')}
)
foreach ($arm in $arms) {
    $name = $arm.n
    $flags = @('--model', $pack, '--tokens-file', $ids, '--max-new', "$maxNew",
               '--prefill', '32768', '--greedy', '--spec', $arm.spec,
               '--expert-profile', $prof) + $arm.extra
    Say "run $name : --spec $arm.spec $($arm.extra -join ' ')"
    $t0 = Get-Date
    Push-Location $repo
    & $bin @flags 1> "$out\$name.out" 2> "$out\$name.log"
    $code = $LASTEXITCODE
    Pop-Location
    $line = (Get-Content "$out\$name.out" -ErrorAction SilentlyContinue |
             Select-String -Pattern '^output\s*:' | Select-Object -First 1).Line
    if (-not $line) {
        Say "run $name : exit $code, no output - last log lines:"
        Get-Content "$out\$name.log" -Tail 3 -ErrorAction SilentlyContinue | ForEach-Object { Say "  $_" }
        continue
    }
    ($line -replace '^output\s*:', '').Trim() | Set-Content "$out\$name.ids"
    Say ("run $name : exit $code, {0} tokens, {1:N0}s" -f (Get-Content "$out\$name.ids" -Raw).Split(' ').Count, ((Get-Date) - $t0).TotalSeconds)
    & $py $dec "$repo" $tdir "$out\$name.ids" 2>&1 | Out-File -Append -Encoding utf8 "$out\$name.preview"
    Get-Content "$out\$name.preview" | Select-Object -First 3
}

function Cmp-Ids($x, $y) {
    $a = @((Get-Content "$out\$x.ids" -ErrorAction SilentlyContinue) -split '\s+')
    $b = @((Get-Content "$out\$y.ids" -ErrorAction SilentlyContinue) -split '\s+')
    if ($a.Count -eq 0 -or $b.Count -eq 0) { return "$x vs $y : unusable" }
    $n = [Math]::Min($a.Count, $b.Count)
    for ($i = 0; $i -lt $n; $i++) { if ($a[$i] -ne $b[$i]) { return "$x vs $y : first divergence at token $i" } }
    return "$x vs $y : identical for $n tokens"
}
Say (Cmp-Ids 'spec0' 'spec8')
Say (Cmp-Ids 'spec0' 'spec2')
Say (Cmp-Ids 'spec2' 'cpu2')
Say "decoded text: $out\<arm>.txt (utf-8)"
