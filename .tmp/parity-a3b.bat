@echo off
rem parity-a3b.bat - the MoE tail's parity test at both expert widths, on the a3b-tail build.
rem 640 is Flash-Next (the regression arm); 2048/512/256/8 is Qwen4-35B-A3B (the new width).
rem Synthetic experts: no GGUF, no model load, so serving can stay up.
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
cmake --build D:\study\ai\adamant-a3b\build --config Release --target dec_moe_parity -j 8
if errorlevel 1 (echo PARITY_BUILD_FAILED & exit /b 1)
echo PARITY_BUILD_DONE
set "EXE=D:\study\ai\adamant-a3b\build\Release\dec_moe_parity.exe"
if not defined EXE (echo PARITY_EXE_NOT_FOUND & exit /b 1)
echo == flash-next 2560/640/512/10
"%EXE%"
echo FLASHNEXT exit=%ERRORLEVEL%
echo == a3b 2048/512/256/8
"%EXE%" --n-embd 2048 --n-ff 512 --n-expert 256 --k 8
echo A3B exit=%ERRORLEVEL%
