@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0serve-engine.ps1" "D:\study\ai\adamant\bin\basalt.c1.exe" %*
