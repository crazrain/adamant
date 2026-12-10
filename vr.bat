@echo off
rem Ask the running Strata server to give VRAM back to other programs, or take it back.
rem   VRAM.bat 12000    keep 12 GB of VRAM free now (the expert cache gives that much back, in ~0.1 s)
rem   VRAM.bat          back to the reserve the engine started with (START-HERE.bat's --vram-reserve-mib)
rem Needs the model's strata-<model>.json to have "vram_elastic": true, and the server to be running.
setlocal
set "BODY={\"reserve_mib\":%~1}"
if "%~1"=="" set "BODY={\"reserve_mib\":null}"
curl.exe -s -X POST http://127.0.0.1:8080/v1/vram -H "Content-Type: application/json" -d "%BODY%"
echo.
rem a double-clicked window stays open; a command-line run returns at once
echo %cmdcmdline% | findstr /i "%~nx0" >nul && pause
