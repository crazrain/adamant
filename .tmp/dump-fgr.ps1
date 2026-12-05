# dump-fgr.ps1 - list the fused_gr_supported symbols the kernels library exports, per shape namespace.
$ErrorActionPreference = 'Continue'
$root = 'D:\study\ai\adamant-a3b2'
$lib = Get-ChildItem -Path "$root\build" -Recurse -Filter 'model_qwen4exp_kernels*.lib' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $lib) { 'no kernels lib'; exit 1 }
"$($lib.Name)  $($lib.LastWriteTime.ToString('MM-dd HH:mm'))"
$db = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64\dumpbin.exe'
$out = & $db /linkermember:1 $lib.FullName 2>&1
"lines: $($out.Count)"
$out | Select-String -Pattern 'fused_gr_supported' | Select-Object -First 12 | ForEach-Object { $_.Line.Trim() }
