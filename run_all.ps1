# Launch CareerTwin Backend and Frontend Concurrently
Write-Host "🧹 Checking & clearing ports 8000 and 3000..." -ForegroundColor Yellow

# Clean up any lingering process on port 8000 or 3000
try {
    $conns = Get-NetTCPConnection -LocalPort 8000, 3000 -ErrorAction SilentlyContinue
    foreach ($conn in $conns) {
        if ($conn.OwningProcess -gt 0) {
            Stop-Process -Id $conn.OwningProcess -Force -ErrorAction SilentlyContinue
        }
    }
} catch {}

Start-Sleep -Seconds 1

Write-Host "🚀 Launching CareerTwin Backend and Frontend..." -ForegroundColor Cyan

# 1. Start FastAPI Backend in new window
Start-Process powershell -ArgumentList "-NoExit", "-Command", "Write-Host 'Starting FastAPI Backend (Port 8000)...' -ForegroundColor Green; cd '$PSScriptRoot\backend'; python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload"

# 2. Start Flutter Frontend in new window (Google Chrome)
Start-Process powershell -ArgumentList "-NoExit", "-Command", "Write-Host 'Starting Flutter App on Google Chrome (Port 3000)...' -ForegroundColor Cyan; cd '$PSScriptRoot'; flutter run -d chrome --web-port=3000"

Write-Host "✅ Both services started successfully on Google Chrome!" -ForegroundColor Green

