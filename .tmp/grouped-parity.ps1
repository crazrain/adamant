# grouped-parity.ps1 - build and run native_grouped_parity (now covering 2048x512 Q8_0 experts).
& "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" | Out-Null
cmake --build D:\study\ai\adamant-a3b2\build --config Release --target native_grouped_parity -j 8 2>&1 |
    Select-String -Pattern 'error|native_grouped_parity.exe' | Select-Object -First 10
Write-Output ("BUILD-EXIT " + $LASTEXITCODE + " " + (Get-Date -Format HH:mm:ss))
& D:\study\ai\adamant-a3b2\build\Release\native_grouped_parity.exe 2>&1 | Select-Object -Last 30
Write-Output ("GROUPED-EXIT " + $LASTEXITCODE + " " + (Get-Date -Format HH:mm:ss))
