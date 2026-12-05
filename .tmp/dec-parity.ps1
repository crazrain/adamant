# dec-parity.ps1 - build and run dec_moe_parity at the a3b pack's geometry (n_embd 2048, n_ff 512, 256 experts, 8 picks).
& "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" > NUL
cmake --build D:\study\ai\adamant-a3b2\build --config Release --target dec_moe_parity -j 8 2>&1 |
    Select-String -Pattern 'error|dec_moe_parity.exe' | Select-Object -First 12
Write-Output ("BUILD-EXIT " + $LASTEXITCODE + " " + (Get-Date -Format HH:mm:ss))
$pack = "D:\study\ai\adamant\models\Qwen4-35B-A3B-KO-Gate-Q8_0.basalt"
& D:\study\ai\adamant-a3b2\build\Release\dec_moe_parity.exe $pack 0,1 --n-embd 2048 --n-ff 512 --n-expert 256 --k 8 2>&1 |
    Select-Object -Last 45
Write-Output ("A3B-EXIT " + $LASTEXITCODE + " " + (Get-Date -Format HH:mm:ss))
