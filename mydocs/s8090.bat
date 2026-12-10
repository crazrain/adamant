@echo off
cd /d D:\study\ai\adamant
.venv\Scripts\python.exe -m serve.server --engine-bin bin\basalt.mg.exe --config 8090_config.json > mydocs\measure\o8090.log 2> mydocs\measure\e8090.log