@echo off
setlocal
cd /d %~dp0
rem Qwen4 page-locks ~34 GB of RAM; refuse to start on top of a running server.
for %%e in (basalt.exe basalt.a3b.exe basalt.a07458a5.exe basalt.a3btail.exe) do (
  tasklist /fi "imagename eq %%e" /nh | find /i "%%e" >nul && (
    echo %%e is already running. Stop it first.
    exit /b 1
  )
)
bin\basalt.a3btail.exe serve --config qwen4-35b-a3b.config
echo %cmdcmdline% | findstr /i "%~nx0" >nul && pause
