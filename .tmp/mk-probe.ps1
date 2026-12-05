# mk-probe.ps1 - build a one-TU probe of fused_gr's three shape copies.
$ErrorActionPreference = 'Continue'
$root = 'D:\study\ai\adamant-a3b2'
$src = "$root\src\models\qwen4exp\kernels"
Copy-Item "$src\fused_gr.cu" "$src\fgr_probe.cu" -Force
Add-Content -Path "$src\fgr_probe.cu" -Value (Get-Content 'D:\study\ai\adamant-a3b2\.tmp-fgr_probe_main.inc' -Raw)
$cm = "$root\CMakeLists.txt"
if (-not (Select-String -Path $cm -Pattern 'fgr_probe' -Quiet)) {
  Add-Content -Path $cm -Value "add_executable(fgr_probe src/models/qwen4exp/kernels/fgr_probe.cu)`ntarget_include_directories(fgr_probe PRIVATE `${_gpu_include_directories})`ntarget_link_libraries(fgr_probe PRIVATE model_qwen4exp_kernels `${_gpu_runtime_target})"
  'added the probe target'
}
Set-Location $root
cmake -B build 2>&1 | Select-String -Pattern 'Error|error' | Select-Object -First 3 | ForEach-Object { $_.Line }
cmake --build build --config Release --target fgr_probe 2>&1 | Select-String -Pattern 'error C|error LNK|FAILED' | Select-Object -First 6 | ForEach-Object { $_.Line }
$e = Get-ChildItem -Path "$root\build" -Recurse -Filter fgr_probe.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
"exe: $e"
if ($e) { & $e 2>&1 | ForEach-Object { $_.Trim() } }
