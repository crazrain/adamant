@echo off
setlocal
cd /d %~dp0
rem Qwen4 page-locks 34.2 GB of RAM; refuse to start on top of a running server.
tasklist /fi "imagename eq basalt.exe" /nh | find /i "basalt.exe" >nul && (
  echo basalt.exe is already running. Stop it first.
  exit /b 1
)
bin\basalt.exe serve --config qwen4-35b-a3b-q8.config
echo %cmdcmdline% | findstr /i "%~nx0" >nul && pause
