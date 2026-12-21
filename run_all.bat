@echo off
echo ========================================================
echo Clearing ports 8000 and 3000 & Starting CareerTwin...
echo ========================================================

powershell -Command "Get-NetTCPConnection -LocalPort 8000, 3000 -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }"

start "CareerTwin FastAPI Backend" cmd /k "cd /d %~dp0backend && python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload"
start "CareerTwin Flutter App" cmd /k "cd /d %~dp0 && flutter run -d chrome --web-port=3000"

echo Services launched on Google Chrome!

