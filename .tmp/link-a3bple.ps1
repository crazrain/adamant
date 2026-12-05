# Link the engine under a new name without touching bin\basalt.exe (it is held by the running server).
# ninja -t commands gives the exact link line CMake would run; the output path is the only thing changed.
$root  = 'D:\study\ai\adamant'
$exp   = 'D:\study\ai\adamant-exp'
$build = "$root\build"
$vcvars = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat'
$out   = "$root\bin\basalt.a3bple.exe"
$log   = "$exp\link-a3bple.log"
$dry   = $args -contains '-DryRun'

function Say($m) { '[' + (Get-Date -Format 'HH:mm:ss') + '] ' + $m }

Say 'link line: ninja -t commands .../bin/basalt.exe'
$cmds = cmd /c "call `"$vcvars`" >nul 2>&1 && cd /d `"$build`" && ninja -t commands D:/study/ai/adamant/bin/basalt.exe" 2>&1
$link = $cmds | Where-Object { $_ -match 'vs_link_exe' } | Select-Object -Last 1
if (-not $link) { Say 'no link command found'; $cmds | Select-Object -Last 4 | ForEach-Object { Say "  $_" }; exit 1 }
Say ('link line found, ' + $link.Length + ' chars')

$new = $link
foreach ($p in @('D:/study/ai/adamant/bin/basalt.exe', 'D:\study\ai\adamant\bin\basalt.exe', 'bin/basalt.exe', 'bin\basalt.exe')) {
    $new = $new -replace [regex]::Escape($p), ($p -replace 'basalt\.exe', 'basalt.a3bple.exe')
}
if ($new -eq $link) { Say 'the output path was not found in the link line'; $link.Substring(0, [Math]::Min(300, $link.Length)) | ForEach-Object { Say "  $_" }; exit 1 }
Say ('out -> ' + (($new | Select-String -Pattern '/OUT:[^ ]+' -AllMatches).Matches | ForEach-Object { $_.Value }) -join ' ')
if ($dry) { Say 'dry-run: nothing linked'; exit 0 }

Say "link -> bin\basalt.a3bple.exe"
cmd /c "call `"$vcvars`" >nul 2>&1 && cd /d `"$build`" && $new" 2>&1 | Out-File -Encoding utf8 $log
$code = $LASTEXITCODE
Say "link exit $code (log $log)"
if ($code -ne 0) { Get-Content $log | Select-String -Pattern 'error|fatal|LNK' | Select-Object -Last 6 | ForEach-Object { Say "  $_" }; exit 1 }
if (-not (Test-Path $out)) { Say "no $out"; exit 1 }
$fi = Get-Item $out
Say ("bin\basalt.a3bple.exe  $([math]::Round($fi.Length/1MB,1)) MB  md5 " + (Get-FileHash -Algorithm MD5 $out).Hash.ToLower())
