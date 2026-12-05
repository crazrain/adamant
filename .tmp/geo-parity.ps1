# geo-parity.ps1 - gdn/hc8/gr parity at the a3b pack's widths, then the Flash defaults as a regression.
$root = "D:\study\ai\adamant-a3b2"
& "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" | Out-Null
cmake --build $root\build --config Release --target gdn_parity hc8_parity gr_parity -j 8 2>&1 |
    Select-String -Pattern 'error|_parity.exe' | Select-Object -First 12
Write-Output ("BUILD-EXIT " + $LASTEXITCODE + " " + (Get-Date -Format HH:mm:ss))
$exes = @{ gdn = "$root\build\Release\gdn_parity.exe"; hc8 = "$root\build\Release\hc8_parity.exe"; gr = "$root\build\Release\gr_parity.exe" }
foreach ($name in @("gdn", "hc8", "gr")) {
    Write-Output "== $name at 2048/32-16/256"
    switch ($name) {
        gdn { & $exes[$name] --h-k 16 --h-v 32 2>&1 | Select-Object -Last 12 }
        hc8 { & $exes[$name] --n-embd 2048 --lr 256 2>&1 | Select-Object -Last 12 }
        gr  { & $exes[$name] --n-embd 2048 --lr 256 2>&1 | Select-Object -Last 12 }
    }
    Write-Output ("A3B-" + $name.ToUpper() + "-EXIT " + $LASTEXITCODE)
    Write-Output "== $name at the Flash defaults"
    switch ($name) {
        gdn { & $exes[$name] 2>&1 | Select-Object -Last 6 }
        default { & $exes[$name] 2>&1 | Select-Object -Last 6 }
    }
    Write-Output ("FLASH-" + $name.ToUpper() + "-EXIT " + $LASTEXITCODE)
}
