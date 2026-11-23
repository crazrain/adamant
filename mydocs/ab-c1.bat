@echo off
rem gate for item 1 (upstream 5d129446): greedy A/B production basalt.exe vs candidate basalt.c1.exe.
rem Take serving down, double-click, walk away. Verdict: measure\ab-greedy-latest.txt -> RESULT.txt.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ab-greedy.ps1" "D:\study\ai\adamant\bin\basalt.exe" "D:\study\ai\adamant\bin\basalt.c1.exe"
