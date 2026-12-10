$pids = (Get-Process basalt -ErrorAction SilentlyContinue).Id
if (-not $pids) { 'basalt 없음'; exit }
$pid0 = $pids[0]
$cs = Get-Counter '\Thread(basalt*)\% Processor Time' -SampleInterval 2 -MaxSamples 1 -ErrorAction SilentlyContinue
$samples = $cs.CounterSamples | Where-Object { $_.InstanceName -like "*/${pid0}_*" }
$hot = @($samples | Where-Object { $_.CookedValue -gt 50 })
"basalt pid=$pid0  스레드 총 $($samples.Count)  50%이상: $($hot.Count)"
$samples | Sort-Object CookedValue -Descending | Select-Object -First 6 |
  ForEach-Object { '  {0,6:N0}%  {1}' -f ($_.CookedValue / 20), $_.InstanceName }
