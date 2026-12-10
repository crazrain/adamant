@echo off
setlocal
cd /d %~dp0
rem a3b.bat - serve the A3B pack (Qwen4-35B-A3B-KO-Gate-Q8_0) with the rdi build,
rem the one that carries the expert row-width fix. Ctrl+C stops the server.
rem The pack page-locks ~35 GiB; refuse to start on top of a running server (Swift included).
tasklist /FO CSV /NH 2>nul | findstr /i basalt >nul && (
    echo an engine is already running - stop it first
    exit /b 1
)
bin\basalt.rdi.exe serve --config qwen4-35b-a3b-r6000.config
echo %cmdcmdline% | findstr /i "%~nx0" >nul && pause
