$ErrorActionPreference = 'Continue'
# take serving down
Get-CimInstance Win32_Process -Filter "name='python.exe'" | Where-Object { $_.CommandLine -match 'serve\.server' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Get-Process -Name basalt* -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 3
$py  = 'D:\study\ai\adamant\.venv\Scripts\python.exe'
$eng = 'd:\study\ai\adamant\bin\basalt.113ac15e.exe'
$cfg = 'd:\study\ai\adamant\iq3_test_config.json'
New-Item -ItemType Directory -Force 'D:\study\ai\adamant-exp\measure' | Out-Null
Start-Process -FilePath $py -ArgumentList @('-m','serve.server','--engine-bin',$eng,'--config',$cfg) `
    -WorkingDirectory 'D:\study\ai\adamant' -WindowStyle Hidden `
    -RedirectStandardOutput 'D:\study\ai\adamant-exp\measure\serve-guardtest.out.log' `
    -RedirectStandardError 'D:\study\ai\adamant-exp\measure\serve-guardtest.err.log'
$ok = $false; $dl = (Get-Date).AddSeconds(240)
while ((Get-Date) -lt $dl) {
    try { Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:8080/health' -TimeoutSec 3 | Out-Null; $ok = $true; break }
    catch { Start-Sleep -Seconds 5 }
}
if ($ok) { 'READY' } else { 'TIMEOUT' }
wmic process where "name like 'basalt%'" get CommandLine /format:list 2>$null | Select-String 'degenerate'
