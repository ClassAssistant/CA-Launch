@echo off
rem 双击即可启动；参数会透传（例如 run.bat --page 2）
setlocal
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" (
  echo 找不到虚拟环境 .venv
  echo 先执行: python -m venv .venv ^&^& .venv\Scripts\python.exe -m pip install -r requirements.txt
  pause
  exit /b 1
)
".venv\Scripts\python.exe" main.py %*
if errorlevel 1 pause
