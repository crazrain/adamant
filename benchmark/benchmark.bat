
@echo off
setlocal
cd /d "%~dp0"

if "%~1"=="" (
    echo Usage: benchmark.bat IQ3 ^| IQ4 ^| REPORT
    exit /b 1
)

where py >nul 2>nul
if %errorlevel%==0 (
    py -3 benchmark.py %*
) else (
    python benchmark.py %*
)

if errorlevel 1 (
    echo.
    echo Benchmark failed. Check the error above.
    pause
    exit /b 1
)

if /i not "%~1"=="REPORT" (
    echo.
    pause
)
