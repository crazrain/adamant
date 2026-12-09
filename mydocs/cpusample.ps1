$cores = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
1..6 | ForEach-Object {
    $os = (Get-Counter '\Processor(_Total)\% Processor Time').CounterSamples[0].CookedValue / $cores
    $per = (Get-Counter '\Processor(*)\% Processor Time').CounterSamples |
        Where-Object { $_.InstanceName -notmatch '_Total' } | ForEach-Object { $_.CookedValue / 100 }
    $a = @{}
    Get-Process basalt -ErrorAction SilentlyContinue | ForEach-Object { $a[$_.Id] = $_.CPU }
    Start-Sleep 2
    $d = 0.0
    Get-Process basalt -ErrorAction SilentlyContinue |
        Where-Object { $a.ContainsKey($_.Id) } | ForEach-Object { $d += $_.CPU - $a[$_.Id] }
    $busy = @($per | Where-Object { $_ -gt 0.9 }).Count
    '{0}  총 {1,5:N1}%  basalt {2,5:N2}코어  90%이상 포화코어 {3}/20' -f (Get-Date -Format HH:mm:ss), $os, ($d / 2), $busy
}
