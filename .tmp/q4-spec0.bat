@echo off
setlocal
cd /d %~dp0
rem spec 0 probe: no verify windows, grammar off, fresh conversation cache.
for %%e in (basalt.exe basalt.a3b.exe basalt.a07458a5.exe basalt.a3b.exe) do (
  tasklist /fi "imagename eq %%e" /nh | find /i "%%e" >nul && (
    echo %%e is already running. Stop it first.
    exit /b 1
  )
)
bin\basalt.a3b.exe serve --config qwen4-spec0.config
echo %cmdcmdline% | findstr /i "%~nx0" >nul && pause
