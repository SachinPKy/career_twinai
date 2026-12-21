# Launch CareerTwin Backend and Flutter App on Android Emulator Concurrently
Write-Host "🚀 Launching CareerTwin Backend & Android Emulator..." -ForegroundColor Cyan

# 1. Start FastAPI Backend
Start-Process powershell -ArgumentList "-NoExit", "-Command", "Write-Host 'Starting FastAPI Backend...' -ForegroundColor Green; cd '$PSScriptRoot\backend'; python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload"

# 2. Launch Android Emulator and Flutter App
Start-Process powershell -ArgumentList "-NoExit", "-Command", "Write-Host 'Launching Android Emulator & Flutter App...' -ForegroundColor Cyan; cd '$PSScriptRoot'; flutter emulators --launch Pixel_7; flutter run -d emulator-5554"

Write-Host "✅ Both services started concurrently!" -ForegroundColor Green
