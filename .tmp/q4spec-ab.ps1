# q4spec-ab.ps1 - the chat battery that separates the model from the speculative path.
# Run it once per serving engine: q4spec-ab.bat spec0, then q4spec-ab.bat spec8.
# It starts nothing and stops nothing: serving is the operator's. It only asks the running
# server, records what came back, and measures repetition.
param([string]$Label = 'run', [double]$Temp = 1.0, [switch]$DryRun)
$ErrorActionPreference = 'Continue'
function Say($m) { "[$(Get-Date -Format 'HH:mm:ss')] $m" }

$exp  = 'D:\study\ai\adamant-exp'
$base = 'http://127.0.0.1:8080'
$model = 'Qwen4-35B-A3B'

# Who is serving, by image name and md5: the label is only worth what its engine identity is worth.
$eng = @(Get-CimInstance Win32_Process -Filter "name like 'basalt%'" | Where-Object { $_.Name -like 'basalt*.exe' })
if ($eng.Count -eq 0) { Say 'no basalt engine is serving - start one (qwen4-spec0.bat / qwen4-tail.bat), then run this'; exit 1 }
$names = ($eng | ForEach-Object { $_.Name }) -join ','
$md5s = @($eng | ForEach-Object { if ($_.ExecutablePath) { (Get-FileHash -Algorithm MD5 $_.ExecutablePath).Hash.ToLower() } }) -join ','
Say "serving $names md5 $md5s"

# The alias must be the one served, or every case fails on a model-not-found.
$served = @()
try { $served = @((Invoke-RestMethod -Uri "$base/v1/models" -TimeoutSec 10).data | ForEach-Object { $_.id }) } catch { Say "/v1/models unreadable: $($_.Exception.Message)" }
Say "served models: $($served -join ',')"
if ($served.Count -gt 0 -and $served -notcontains $model) { Say "WARNING: this battery asks for $model, which is not served - these cases will fail" }

$out = "$exp\measure\$(Get-Date -Format 'yyyyMMdd-HHmmss')-q4ab-$Label"
New-Item -ItemType Directory -Force $out | Out-Null
Say "output: $out"
"label=$Label serving=$names md5=$md5s temp=$Temp" | Set-Content "$out\identity.txt"

# The engine log for this model: the newest engine.log under the cache, watched across the run.
$log = Get-ChildItem 'C:\Users\crazrain\.cache\basalt\*\engine.log' -ErrorAction SilentlyContinue |
       Sort-Object LastWriteTime -Descending | Select-Object -First 1
$logBefore = 0
if ($log) { $logBefore = @(Get-Content $log.FullName -ErrorAction SilentlyContinue).Count; Say "engine log $($log.FullName) lines=$logBefore" }

# A coding agent's system prompt, in the shape the client sends it: rules, then tool-call syntax.
# The collapse seen in the reasoning block repeated this syntax verbatim.
$sys = @(
  'You are a coding assistant. Working rules:',
  '- Commits: small and logical, message style area: what it does. Never amend and never force-push.',
  '- Platform code: engine code never names an OS or a compiler. No _WIN32, _MSC_VER, __linux__,',
  '  <windows.h>, <sys/mman.h>, <unistd.h> or raw OS calls (mmap, pread, pthread, fork/exec, dlopen,',
  '  /proc, /sys) outside src/platform/ and include/basalt/platform/.',
  '- Log lines: every engine stderr line goes through include/basalt/log.hpp with its real level.',
  '- Docs are bilingual (English + Simplified Chinese). Every English doc file has a Chinese counterpart.',
  'Tools:',
  "- bash(command, timeout, pty, async, notify, name, ready) - persistent shell; async defers results.",
  "- o2ctl mcp mount <name> -- <cmd> [args] (stdio; --cwd, --env K=V) or --url <url> [--header 'K: V'] [--token T];",
  '  --replace swaps a mount. Its tools are announced once mounted.',
  '- read(path) - local path, internal URI, or URL; selectors inline (:50, :50-200, :raw).',
  '- edit(path, old_string, new_string) - content-addressed replacement.',
  '- task(agent, tasks[], context) - spawn subagents; results auto-deliver.'
) -join "`n"

$cases = @(
  @{ name = 'ko-greet'; sys = '';      user = '안녕'; max = 256 }
  @{ name = 'en-math';  sys = '';      user = 'Reply in exactly two English sentences: what is 12 times 12?'; max = 128 }
  @{ name = 'agent-ko'; sys = $sys;    user = '안녕'; max = 512 }
  @{ name = 'agent-ko2'; sys = $sys;   user = '한글로 답변해'; max = 512 }
)

if ($DryRun) {
    Say 'dry-run: nothing is sent'
    foreach ($c in $cases) {
        $n = 1; if ($c.sys) { $n = 2 }
        Say ("  would POST /v1/chat/completions model=$model msgs=$n max_tokens=$($c.max) temp=$Temp case=$($c.name) sys_chars=$($c.sys.Length) user=$($c.user) user_cp=" + ((($c.user.ToCharArray() | Select-Object -First 4 | ForEach-Object { [int]$_ }) -join ',')))
    }
    $probe = @{ model = $model; messages = @(@{ role = 'user'; content = '안녕' }); max_tokens = 8 } | ConvertTo-Json -Depth 6 -Compress
    Say ('  wire probe (bytes sent as UTF-8): ' + $probe)
    Say "dry-run: files would land in $out"
    exit 0
}

function Rep([string]$s) {
    if ([string]::IsNullOrEmpty($s)) { return 'empty' }
    $c = $s.ToCharArray()
    $best = 1; $cur = 1
    for ($i = 1; $i -lt $c.Length; $i++) {
        if ($c[$i] -eq $c[$i-1]) { $cur++; if ($cur -gt $best) { $best = $cur } } else { $cur = 1 }
    }
    $w = @($s -split '\s+' | Where-Object { $_ })
    $uniq = @($w | Select-Object -Unique).Count
    $gram = @{}
    for ($i = 0; $i + 4 -le $w.Length; $i++) {
        $g = ($w[$i..($i+3)] -join ' ')
        if ($gram.ContainsKey($g)) { $gram[$g]++ } else { $gram[$g] = 1 }
    }
    $top = @($gram.GetEnumerator() | Sort-Object -Property Value -Descending | Select-Object -First 1)
    $t = if ($top.Count -gt 0 -and $top[0].Value -gt 1) { " 4gram x$($top[0].Value) '$($top[0].Key)'" } else { ' 4gram none-repeated' }
    "chars=$($s.Length) words=$($w.Length) uniq=$uniq longest-char-run=$best$t"
}

$lines = @()
foreach ($c in $cases) {
    $msgs = @()
    if ($c.sys) { $msgs += @{ role = 'system'; content = $c.sys } }
    $msgs += @{ role = 'user'; content = $c.user }
    $body = @{ model = $model; messages = $msgs; max_tokens = $c.max; temperature = $Temp } | ConvertTo-Json -Depth 6 -Compress
    Say "case $($c.name) (sys=$([bool]$c.sys) max=$($c.max))"
    $t0 = Get-Date
    try {
        # PS 5.1 decodes a charset-less application/json response as ISO-8859-1, which turns non-ASCII
        # replies into mojibake. Read the bytes and decode them as UTF-8.
        $resp = Invoke-WebRequest -Uri "$base/v1/chat/completions" -Method Post `
                -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) `
                -TimeoutSec 600 -UseBasicParsing
        $r = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray()) | ConvertFrom-Json
    } catch {
        Say "case $($c.name) FAILED: $($_.Exception.Message)"
        $lines += "$($c.name): request failed $($_.Exception.Message)"
        continue
    }
    $secs = [math]::Round(((Get-Date) - $t0).TotalSeconds, 1)
    $ch = $r.choices[0]; $m = $ch.message
    $raw = $r | ConvertTo-Json -Depth 12
    $raw | Set-Content "$out\$($c.name).json" -Encoding UTF8
    $cont = if ($m.content) { $m.content } else { '' }
    $reas = if ($m.reasoning_content) { $m.reasoning_content } else { '' }
    $comp = $r.usage.completion_tokens
    $rate = if ($comp -and $secs -gt 0) { [math]::Round($comp / $secs, 1) } else { 0 }
    "content: $cont" | Set-Content "$out\$($c.name).content.txt" -Encoding UTF8
    "reasoning: $reas" | Set-Content "$out\$($c.name).reason.txt" -Encoding UTF8
    $line = "$($c.name): finish=$($ch.finish_reason) completion=$comp ${secs}s ${rate}t/s"
    Say $line
    Say ("  content: " + (Rep $cont))
    Say ("  reason : " + (Rep $reas))
    $head = if ($cont) { ($cont -replace '\s+', ' ').Substring(0, [Math]::Min(160, ($cont -replace '\s+', ' ').Length)) } else { '(no content)' }
    $rhead = if ($reas) { ($reas -replace '\s+', ' ').Substring(0, [Math]::Min(160, ($reas -replace '\s+', ' ').Length)) } else { '(no reasoning)' }
    $lines += @($line,
                "  content " + (Rep $cont),
                "  content head: $head",
                "  reasoning " + (Rep $reas),
                "  reasoning head: $rhead")
}

# What the engine said about these requests: the repetition guard, the tail gate, any crash.
if ($log) {
    $now = @(Get-Content $log.FullName -ErrorAction SilentlyContinue)
    $new = @()
    if ($now.Count -gt $logBefore) { $new = $now[$logBefore..($now.Count - 1)] }
    $hits = @($new | Select-String -Pattern 'repeated|degenerate|tail is off|device-planned|layer \d+ never rang|routed id|error|verify:|decode timing' |
              Select-Object -Last 40)
    ($hits | ForEach-Object { $_.Line }) | Set-Content "$out\engine-lines.txt" -Encoding UTF8
    Say "engine log: $($new.Count) new lines, $($hits.Count) of interest -> engine-lines.txt"
    $lines += "engine log new=$($new.Count) hits=$($hits.Count)"
    foreach ($h in $hits | Select-Object -Last 8) { $lines += "  log: " + ($h.Line -replace '\s+', ' ') }
}

$lines | Set-Content "$out\summary.txt" -Encoding UTF8
Say "summary: $out\summary.txt"
Say 'take the whole folder; the label is only as good as the md5 in identity.txt'
