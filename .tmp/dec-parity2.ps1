# dec-parity2.ps1 - dec_moe_parity's synthetic paths at the a3b geometry (no pack file).
$exe = "D:\study\ai\adamant-a3b2\build\Release\dec_moe_parity.exe"
$g = "--n-embd","2048","--n-ff","512","--n-expert","256","--k","8"
Write-Output "== kq (synthetic Q8 experts)"
& $exe --kq $g 2>&1 | Select-Object -Last 25
Write-Output ("KQ-EXIT " + $LASTEXITCODE)
Write-Output "== nvfp4 (synthetic NVFP4 experts)"
& $exe --nvfp4 0 $g 2>&1 | Select-Object -Last 25
Write-Output ("NVFP4-EXIT " + $LASTEXITCODE)
