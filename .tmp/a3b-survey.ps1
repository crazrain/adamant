# a3b-survey.ps1 - map upstream's Qwen4-35B-A3B support line for porting.
$ErrorActionPreference = "Continue"
Set-Location D:\study\ai\basalt-upstream
$range = "8ba264c0..origin/main"

"=== A. commits touching the shape/meta gate (newest first)"
git log --oneline $range -- include/basalt/models/qwen4exp/shape.hpp src/models/qwen4exp/meta.hpp | Select-Object -First 25

"`n=== B. 106cac10 (the a3b shape commit): files and lines"
git show --stat --format="%h %ad %s" --date=short 106cac10 | Select-Object -First 30

"`n=== C. a3b docs in origin/main"
git ls-tree -r --name-only origin/main | Select-String -Pattern "a3b|35b" | Where-Object { $_ -notmatch "community" } | Select-Object -First 12

"`n=== D. tests that name a3b widths"
git grep -n -E "kA3b|2048, 16, 32|--n-embd" origin/main -- tests | Select-Object -First 15 | ForEach-Object { $_.Substring(0, [Math]::Min(130, $_.Length)) }

"`n=== E. Blackwell-only machinery inside the a3b paths"
git grep -n -E "cuTensorMapEncode|cudaLaunchAttributeProgrammatic|cudaLaunchAttributeClusterDimension|nvfp4|NVFP4" origin/main -- src/models/qwen4exp include/basalt/models/qwen4exp | Select-Object -First 12 | ForEach-Object { $_.Substring(0, [Math]::Min(130, $_.Length)) }

"`n=== F. every commit in the range that touches qwen4exp (count, then newest 30)"
(git rev-list --count $range -- src/models/qwen4exp include/basalt/models/qwen4exp tests/models/qwen4exp)
git log --oneline $range -- src/models/qwen4exp include/basalt/models/qwen4exp | Select-Object -First 30

"`n=== G. upstream's a3b shape entry and its gates"
git show origin/main:include/basalt/models/qwen4exp/shape.hpp | Select-Object -First 60

"`n=== H. the fused-read gate upstream added (mtp/forward.cpp)"
git show origin/main:src/models/qwen4exp/decode/mtp/forward.cpp | Select-Object -Skip 5 -First 25

"`n=== I. upstream's a3b greedy-output doc"
git show origin/main:docs/community/runs/qwen4-35b-a3b/02fbe748875e.json 2>$null | Select-Object -First 12
