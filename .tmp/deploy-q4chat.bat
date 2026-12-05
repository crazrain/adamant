@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy-q4chat.ps1" %*
