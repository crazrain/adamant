@echo off
rem build-a3b.bat - configure and build the a3b-tail worktree (the MoE tail width gate).
rem A detached worktree: the experiment tree keeps its own uncommitted edits.
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
if not exist D:\study\ai\adamant-a3b git -C D:\study\ai\adamant-exp worktree add --detach D:\study\ai\adamant-a3b fork/a3b-tail
cmake -S D:\study\ai\adamant-a3b -B D:\study\ai\adamant-a3b\build -G "Visual Studio 17 2022" -A x64 -DCMAKE_CUDA_ARCHITECTURES=89
if errorlevel 1 (echo CONFIG_FAILED & exit /b 1)
cmake --build D:\study\ai\adamant-a3b\build --config Release --target basalt -j 8
echo BUILD_DONE exit=%ERRORLEVEL%
