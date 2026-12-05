@echo off
setlocal
cd /d %~dp0
rem PLE fix (the pack's own head_vocab_sizes / head_offsets): the a3b pack on the device-planned tail at spec 8.
rem Qwen4 page-locks ~34 GB of RAM; refuse to start on top of a running server.
for %%e in (basalt.exe basalt.a3b.exe basalt.a3btail.exe basalt.a3bple.exe) do (
  tasklist /fi "imagename eq %%e" /nh | find /i "%%e" >nul && (
    echo %%e is already running. Stop it first.
    exit /b 1
  )
)
bin\basalt.a3bple.exe serve --config qwen4-35b-a3b-tail.config
echo %cmdcmdline% | findstr /i "%~nx0" >nul && pause
