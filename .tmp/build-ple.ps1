# Build basalt + ple_reader_test on the Windows box and name the engine bin\basalt.a3bple.exe.
# vcvars64 is required: a plain ssh shell has no INCLUDE, so standard headers are "not found".
$root = 'D:\study\ai\adamant'
$exp  = 'D:\study\ai\adamant-exp'
$vcvars = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat'
$log = "$exp\build-ple.log"

function Say($m) { '[' + (Get-Date -Format 'HH:mm:ss') + '] ' + $m }

if (-not (Test-Path $vcvars)) { Say "no vcvars at $vcvars"; exit 2 }
if (-not (Test-Path "$root\build\CMakeCache.txt")) { Say "no build dir ($root\build\CMakeCache.txt)"; exit 2 }

$TestOnly = $args -contains '-TestOnly'
$targets = if ($TestOnly) { 'ple_reader_test' } else { 'basalt ple_reader_test' }
Say "build : cmake --build $root\build --target $targets"
cmd /c "call `"$vcvars`" >nul 2>&1 && cmake --build $root\build --target $targets" 2>&1 | Out-File -Encoding utf8 $log
$code = $LASTEXITCODE
Say "build exit $code (log $log)"
Get-Content $log | Select-String -Pattern 'error|ninja: build stopped|Linking CXX executable' | Select-Object -Last 8 | ForEach-Object { Say "  $_" }
if ($code -ne 0) { exit 1 }

$test = Get-ChildItem -Path "$root\build" -Recurse -Filter ple_reader_test.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if ($test) {
    Say "test exe: $($test.FullName)"
    & $test.FullName --selftest 2>&1 | ForEach-Object { Say "  $_" }
    Say "selftest exit $LASTEXITCODE"
}
if ($TestOnly) { exit 0 }

$exe = Get-ChildItem -Path "$root\build" -Recurse -Filter basalt.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $exe) { Say 'basalt.exe not found under the build dir'; exit 1 }
Say "basalt.exe: $($exe.FullName)  $([math]::Round($exe.Length/1MB,1)) MB  $($exe.LastWriteTime)"
Copy-Item $exe.FullName "$root\bin\basalt.a3bple.exe" -Force
Say ("copied bin\basalt.a3bple.exe md5 " + (Get-FileHash -Algorithm MD5 "$root\bin\basalt.a3bple.exe").Hash.ToLower())
