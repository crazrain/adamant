@echo off
rem gate for the PLE 2048 port: greedy A/B production basalt.exe vs candidate basalt.ple.exe.
rem Take serving down, run it, walk away. Verdict: measure\ab-greedy-latest.txt -> RESULT.txt.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ab-greedy.ps1" "D:\study\ai\adamant\bin\basalt.exe" "D:\study\ai\adamant\bin\basalt.ple.exe"
