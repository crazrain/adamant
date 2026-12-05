# Qwen4 bare-prompt test: does the pack answer a short prompt with no agent context?
# Run AFTER starting qwen4.bat. Nothing here starts or stops a server.
$ErrorActionPreference = "Stop"
$repo = "D:\study\ai\adamant"
$base = "http://127.0.0.1:8080"
$model = "Qwen4-35B-A3B"
$ts = Get-Date -Format "yyyyMMdd-HHmmss"
$out = Join-Path $repo "measure\$ts-q4bare"
New-Item -ItemType Directory -Force -Path $out | Out-Null
function Say($m) { Write-Host ("[" + (Get-Date -Format "HH:mm:ss") + "] " + $m) }

Say "output: $out"

# the engine log we will diff against
$elog = "C:\Users\crazrain\.cache\basalt\*\engine.log"
$log0 = 0
$f = Get-ChildItem "C:\Users\crazrain\.cache\basalt" -Directory | ForEach-Object {
    Join-Path $_.FullName "engine.log" } | Where-Object { Test-Path $_ } |
    Sort-Object { (Get-Item $_).LastWriteTime } -Descending | Select-Object -First 1
if ($f) { $log0 = (Get-Content $f).Count; Say "engine log $f lines=$log0" }

# wait for the server the user started
$ok = $false
for ($i = 0; $i -lt 60; $i++) {
    try { Invoke-RestMethod -Uri "$base/health" -TimeoutSec 5 | Out-Null; $ok = $true; break } catch { Start-Sleep 2 }
}
if (-not $ok) { Say "no server on :8080 - start qwen4.bat first"; exit 1 }
Say "server is up"

function Ask($name, $messages, $maxtok) {
    $body = @{ model = $model; messages = $messages; max_tokens = $maxtok;
               temperature = 1.0; top_p = 0.95; top_k = 20 } | ConvertTo-Json -Depth 8
    $t0 = Get-Date
    Say "case $name (messages=$($messages.Count) max=$maxtok)"
    try {
        $r = Invoke-RestMethod -Uri "$base/v1/chat/completions" -Method Post -ContentType "application/json" `
             -Body $body -TimeoutSec 900
    } catch {
        Say "case $name FAILED: $($_.Exception.Message)"
        "FAILED $($_.Exception.Message)" | Out-File -Append "$out\$name.txt"
        return
    }
    $dt = [math]::Round(((Get-Date) - $t0).TotalSeconds, 1)
    $c = $r.choices[0]
    $content = "$($c.message.content)"
    $reason = ""
    if ($c.message.PSObject.Properties.Name -contains "reasoning_content") { $reason = "$($c.message.reasoning_content)" }
    $fin = $c.finish_reason
    $comp = $r.usage.completion_tokens
    Say ("case {0}: finish={1} completion={2} {3}s" -f $name, $fin, $comp, $dt)
    $rep = @"
== $name
finish: $fin  completion: $comp  seconds: $dt
--- content ($($content.Length) chars) ---
$content
--- reasoning ($($reason.Length) chars, first 600) ---
$($reason.Substring(0, [Math]::Min(600, $reason.Length)))
"@
    $rep | Out-File -Encoding utf8 "$out\$name.txt"
    Say ("  content: " + ($content -replace "\r?\n", " ").Substring(0, [Math]::Min(160, $content.Length)))
    Say ("  reason : " + ($reason -replace "\r?\n", " ").Substring(0, [Math]::Min(160, $reason.Length)))
}

# 1. bare: one user line, no system prompt, no tools, no agent history
Ask "bare" @(@{ role = "user"; content = "안녕. 두 문장으로 답해줘." }) 64

# 2. reproduce: the agent's own system prompt on top of the same line
$sys = "You are a coding assistant."
$agents = Join-Path $repo "AGENTS.md"
if (Test-Path $agents) { $sys = (Get-Content $agents -Raw) + "`n" + $sys }
Ask "sys" @(@{ role = "system"; content = $sys }, @{ role = "user"; content = "안녕. 두 문장으로 답해줘." }) 64

# 3. bare again: does the output repeat verbatim turn to turn?
Ask "bare2" @(@{ role = "user"; content = "고마워. 두 문장으로 답해줘." }) 64

# engine log lines of interest since we started
if ($f) {
    $lines = Get-Content $f
    $new = $lines[$log0..([Math]::Max($log0, $lines.Count - 1))]
    $hit = $new | Select-String -Pattern "prompt [0-9]+ tokens|degenerate|RAM guard|RAM low|resident RAM|guard [0-9.]+ GiB|elastic KV|error"
    "engine log lines of interest:" | Out-File -Encoding utf8 "$out\engine-lines.txt"
    $hit | ForEach-Object { $_.Line } | Out-File -Append -Encoding utf8 "$out\engine-lines.txt"
    Say ("engine log: " + $new.Count + " new lines, " + @($hit).Count + " of interest -> engine-lines.txt")
    foreach ($l in ($hit | Select-Object -First 8)) { Say ("  " + $l.Line.Substring(0, [Math]::Min(150, $l.Line.Length))) }
}
Say "summary: $out"
