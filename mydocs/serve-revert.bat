@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0serve-revert.ps1" %*
