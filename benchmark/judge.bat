@echo off
setlocal
cd /d "%~dp0"

where py >nul 2>nul
if %errorlevel%==0 (
    py -3 judge.py
) else (
    python judge.py
)

if errorlevel 1 (
    echo.
    echo Judge failed. Check the error above.
    pause
    exit /b 1
)

echo.
pause
