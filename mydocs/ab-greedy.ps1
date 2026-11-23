# ab-greedy.ps1 - one-shot A/B greedy identity: original vs patched engine, same prompt ids, diff the tokens.
# Take serving down first (the engine runs need the VRAM), then run D:\study\ai\adamant-exp\ab-greedy.bat.
# --help prints usage and the resolved commands; --dry-run checks every precondition, prints each step, executes nothing.
$DryRun = $args -contains '--dry-run' -or $args -contains '-DryRun'
$Help   = $args -contains '--help' -or $args -contains '-h'
$ErrorActionPreference = 'Continue'
$root  = 'D:\study\ai\adamant-exp'
$repo  = 'D:\study\ai\adamant'
$orig  = "$root\bin\Release\basalt-old.exe"             # the pre-port build (7807b5f2, engine tree identical to the deployed one before the console port)
$patch = "$root\bin\Release\basalt.exe"                 # the console-figures build (mac-phase2-exp, 652c0d96)
# positional overrides: ab-greedy.bat [origExe] [patchExe] - for item gates the baseline is the running build
if ($args.Count -ge 1 -and $args[0] -notmatch '^-') { $orig = $args[0] }
if ($args.Count -ge 2 -and $args[1] -notmatch '^-') { $patch = $args[1] }
$pack  = "$repo\models\Qwen3.8-FN-UD-IQ3_XXS.basalt"
$ids   = "$repo\data\bench\conv.ids"                    # pre-tokenized chat prompt (the bench fixture)
$prof  = "$repo\data\profiles\my-iq3xxs.bin"            # same placement on both sides; read-only, no -save
$maxNew = 256
$flags = @('--model',$pack,'--tokens-file',$ids,'--max-new',"$maxNew",'--spec','4','--prefill','32768','--greedy',
          '--max-context','262144','--kv','int8','--kv-resident','32768','--expert-profile',$prof,'--gpu','0')
$ts    = Get-Date -Format 'yyyyMMdd-HHmmss'
$out   = "$root\measure\$ts-abgreedy"

function Say([string]$m) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) }

if ($Help) {
    Say 'usage: ab-greedy.bat [--help | --dry-run]'
    Say '  (no args)  run both engines and diff. Take serving down first.'
    Say '  --help     this text plus the resolved commands'
    Say '  --dry-run  simulate: check every precondition, print each step, execute nothing'
    foreach ($v in @(@('orig',$orig), @('patch',$patch))) {
        Say "engine: $repo> `"$($v[1])`" $($flags -join ' ')   [$($v[0]), stdout->tokens-$($v[0]).txt, stderr->log]"
    }
    Say "diff : compare tokens-orig.txt tokens-patch.txt line by line"
    Say "out  : $out\ (tokens-*.txt, *.log, RESULT.txt)"
    return
}

# preconditions
$fail = @()
foreach ($f in @($orig,$patch,$pack,$ids)) { if (-not (Test-Path $f)) { $fail += "missing: $f" } }
if (-not (Test-Path $prof)) { Say "warn: expert profile $prof missing - both sides place from scratch (still identical inputs)" }
$running = @(Get-Process -Name basalt* -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
    if ($DryRun) { Say "warn: basalt.exe is running (PID $($running.Id -join ',')) - take serving down before the real run" }
    else { $fail += "basalt.exe is running (PID $($running.Id -join ',')) - take serving down first" }
}
if ($fail.Count -gt 0) { foreach ($f in $fail) { Say "FAIL $f" }; exit 1 }

if ($DryRun) {
    Say 'dry-run: preconditions OK'
    Say "would create $out"
    foreach ($v in @(@('orig',$orig), @('patch',$patch))) {
        Say "would run: cd $repo; `"$($v[1])`" $($flags -join ' ') > $out\tokens-$($v[0]).txt 2> $out\$($v[0]).log"
    }
    Say 'would diff the two token files and write RESULT.txt'
    exit 0
}

New-Item -ItemType Directory -Force -Path $out | Out-Null
Say "output: $out"

$code = @{}
foreach ($v in @(@('orig',$orig), @('patch',$patch))) {
    $name = $v[0]; $bin = $v[1]
    Say "run $name : loading + generating $maxNew greedy tokens (a few minutes)"
    $t0 = Get-Date
    Push-Location $repo
    & $bin @flags 1> "$out\tokens-$name.txt" 2> "$out\$name.log"
    $code[$name] = $LASTEXITCODE
    Pop-Location
    $n = @(Get-Content "$out\tokens-$name.txt" -ErrorAction SilentlyContinue).Count
    Say ("run $name : exit {0}, {1} T-lines, {2:N0}s" -f $code[$name], $n, ((Get-Date) - $t0).TotalSeconds)
}

$verdict = 'FAIL'
$detail = ''
if ($code['orig'] -ne 0 -or $code['patch'] -ne 0) {
    $detail = "engine exit codes orig=$($code['orig']) patch=$($code['patch']) - see the .log files"
} else {
    # stdout carries timing stats that differ run to run; only the 'output :' line holds the generated ids.
    $oa = (Get-Content "$out\tokens-orig.txt"  | Select-String -Pattern '^output\s*:' | Select-Object -First 1).Line
    $ob = (Get-Content "$out\tokens-patch.txt" | Select-String -Pattern '^output\s*:' | Select-Object -First 1).Line
    $pa = (Get-Content "$out\tokens-orig.txt"  | Select-String -Pattern '^prompt\s*:'  | Select-Object -First 1).Line
    $pb = (Get-Content "$out\tokens-patch.txt" | Select-String -Pattern '^prompt\s*:'  | Select-Object -First 1).Line
    if (-not $oa -or -not $ob) { $detail = 'no "output :" line in one of the runs - see the .log files' }
    elseif ($pa -ne $pb)        { $detail = 'prompt lines differ - the two runs did not get the same input' }
    else {
        $a = ($oa -replace '^output\s*:','').Trim() -split '\s+'
        $b = ($ob -replace '^output\s*:','').Trim() -split '\s+'
        if ($a.Count -ne $b.Count) { $detail = "length differs: orig $($a.Count) vs patch $($b.Count)" }
        else {
            $bad = -1
            for ($i = 0; $i -lt $a.Count; $i++) { if ($a[$i] -ne $b[$i]) { $bad = $i; break } }
            if ($bad -lt 0) { $verdict = 'PASS'; $detail = "$($a.Count) tokens identical (greedy, --spec 4)" }
            else { $detail = "first mismatch at token $bad : orig '$($a[$bad])' vs patch '$($b[$bad])'" }
        }
    }
}
Say "$verdict : $detail"

# decode rates: the engine's own stats lines from each stderr log, so the verdict file alone
# answers both questions (identity and speed) without opening the logs.
$rates = @{}
foreach ($v in @(@('orig',$orig), @('patch',$patch))) {
    $name = $v[0]
    $lines = @(Get-Content "$out\$name.log" -ErrorAction SilentlyContinue | Select-String -Pattern 'tok|t/s' | Select-Object -Last 4 | ForEach-Object { $_.Line.Trim() })
    $rates[$name] = $lines
    foreach ($l in $lines) { Say "rate $name : $l" }
}

$result = @("$verdict : $detail")
foreach ($name in @('orig','patch')) {
    $result += "rate ${name}:"
    $result += ($rates[$name] | ForEach-Object { "  $_" })
}
$result += "output dir: $out"
$result | Set-Content "$out\RESULT.txt"
"$ts  $verdict  $out" | Set-Content "$root\measure\ab-greedy-latest.txt"
if ($verdict -eq 'PASS') { exit 0 } else { exit 1 }
