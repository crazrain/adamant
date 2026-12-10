# dump-obj.ps1 - where each fused_gr_supported symbol lives in fused_gr.obj.
$ErrorActionPreference = 'Continue'
$db = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64\dumpbin.exe'
$obj = Get-ChildItem -Path 'D:\study\ai\adamant-a3b2\build' -Recurse -Filter 'fused_gr.obj' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $obj) { 'no obj'; exit 1 }
"$($obj.FullName)  $($obj.LastWriteTime.ToString('MM-dd HH:mm'))  size $($obj.Length)"
$out = & $db /symbols $obj.FullName 2>&1
"lines: $($out.Count)"
for ($i = 0; $i -lt $out.Count; $i++) {
  if ($out[$i] -match 'fused_gr_supported') {
    $blk = $out[$i..([Math]::Min($i + 2, $out.Count - 1))] -join ' | '
    $blk.Trim().Substring(0, [Math]::Min(190, $blk.Trim().Length))
  }
}
