param(
    [string]$Device = "",
    [switch]$Web,
    [switch]$Refresh
)

$ErrorActionPreference = "Stop"
$projectRoot = $PSScriptRoot
$backendDir = Join-Path $projectRoot "backend"
$venvPython = Join-Path $backendDir ".venv\Scripts\python.exe"
$apiProcess = $null
$ownsApiProcess = $false
$apiOut = Join-Path $env:TEMP "careertwin-api-$PID.out.log"
$apiErr = Join-Path $env:TEMP "careertwin-api-$PID.err.log"

function Test-CareerTwinApi {
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:8000/api/health" -TimeoutSec 2
        return $health.status -eq "healthy" -and $health.application -eq "CareerTwin" -and (-not $Web -or $health.web)
    } catch {
        return $false
    }
}

function Test-PortInUse([int]$Port) {
    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $client.Connect("127.0.0.1", $Port)
        return $true
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

try {
    if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
        throw "Python was not found. Install Python 3.10 or newer, then run this command again."
    }
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
        throw "Flutter was not found. Install Flutter and add its bin folder to PATH."
    }

    if (-not (Test-Path $venvPython)) {
        Write-Host "Creating the backend Python environment..." -ForegroundColor Cyan
        & python -m venv (Join-Path $backendDir ".venv")
        if ($LASTEXITCODE -ne 0) { throw "Could not create the Python virtual environment." }
    }

    $requirements = Join-Path $backendDir "requirements.txt"
    $stamp = Join-Path $backendDir ".venv\careertwin-requirements.sha256"
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = [BitConverter]::ToString($sha.ComputeHash([System.IO.File]::ReadAllBytes($requirements)))
    } finally {
        $sha.Dispose()
    }
    $hasStamp = Test-Path -LiteralPath $stamp
    $refreshPython = $Refresh -or ($hasStamp -and ((Get-Content -LiteralPath $stamp -Raw).Trim() -ne $hash))
    if (-not $refreshPython) {
        & $venvPython -c "from importlib.util import find_spec; import sys; sys.exit(int(any(find_spec(m) is None for m in 'fastapi uvicorn firebase_admin networkx numpy sklearn langgraph langchain_core langchain_community langchain_google_genai pypdf pandas multipart dotenv joblib pydantic langchain pypdfium2 PIL zxingcpp requests pywebpush'.split())))"
        $refreshPython = $LASTEXITCODE -ne 0
    }
    if ($refreshPython) {
        Write-Host "Installing backend dependencies..." -ForegroundColor Cyan
        & $venvPython -m pip install -r $requirements
        if ($LASTEXITCODE -ne 0) { throw "Backend dependency installation failed." }
    }
    if (-not $hasStamp -or $refreshPython) { Set-Content -LiteralPath $stamp -Value $hash }

    $packageConfig = Join-Path $projectRoot ".dart_tool\package_config.json"
    $pubspec = Join-Path $projectRoot "pubspec.yaml"
    $flutterDepsReady = (Test-Path $packageConfig) -and
        ((Get-Item $packageConfig).LastWriteTime -ge (Get-Item $pubspec).LastWriteTime)

    Push-Location $projectRoot
    try {
        if ($flutterDepsReady -and -not $Refresh) {
            Write-Host "Flutter dependencies are already resolved; skipping pub get." -ForegroundColor Green
        } else {
            Write-Host "Installing Flutter dependencies..." -ForegroundColor Cyan
            & flutter pub get
            if ($LASTEXITCODE -ne 0) {
                # pub get may finish resolving packages and update package_config.json, then fail
                # when Windows temporarily locks pubspec.lock. Reuse the completed resolution.
                $resolvedAfterFailure = (Test-Path $packageConfig) -and
                    ((Get-Item $packageConfig).LastWriteTime -ge (Get-Item $pubspec).LastWriteTime)
                if (-not $resolvedAfterFailure) {
                    throw "Flutter dependency installation failed. Close other Flutter/Dart processes and retry."
                }
                Write-Warning "Flutter resolved dependencies, but Windows could not update pubspec.lock. Continuing with the generated package configuration."
            }
        }
    } finally {
        Pop-Location
    }

    if ($Web) {
        Push-Location $projectRoot
        try {
            $bundle = Join-Path $projectRoot "build\web\main.dart.js"
            $compile = $Refresh -or -not (Test-Path -LiteralPath $bundle) -or -not (Test-Path "build\web\index.html")
            if (-not $compile) {
                $builtAt = (Get-Item -LiteralPath $bundle).LastWriteTimeUtc
                $updated = Get-ChildItem -LiteralPath "lib", "assets", "web", "backend\data\career_knowledge" -Recurse -File |
                    Where-Object { $_.LastWriteTimeUtc -gt $builtAt } | Select-Object -First 1
                $compile = ($null -ne $updated) -or ((Get-Item $pubspec).LastWriteTimeUtc -gt $builtAt) -or
                    ((Test-Path "pubspec.lock") -and ((Get-Item "pubspec.lock").LastWriteTimeUtc -gt $builtAt))
            }
            if ($compile) {
                Write-Host "Building the CareerTwin web client..." -ForegroundColor Cyan
                & flutter build web --no-pub --release --no-web-resources-cdn --pwa-strategy=none --no-version-check
                if ($LASTEXITCODE -ne 0) { throw "The web build failed. Check the Flutter output above." }
            }
            if (Test-CareerTwinApi) {
                Write-Host "CareerTwin is already running at http://localhost:8000/ . Restart the original process after backend changes." -ForegroundColor Green
                return
            }
            if (Test-PortInUse 8000) { throw "Port 8000 is in use by another service or an older build. Stop it before restarting CareerTwin." }
            Write-Host "Starting CareerTwin at http://localhost:8000/ . Wait for application startup. Ctrl+C stops the app." -ForegroundColor Green
            Set-Location -LiteralPath $backendDir
            & $venvPython -u -B -m uvicorn main:app --host 127.0.0.1 --port 8000
            if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne -1073741510 -and $LASTEXITCODE -ne 130) { throw "CareerTwin stopped. Check the API output above." }
            return
        } finally {
            Pop-Location
        }
    }

    if (Test-CareerTwinApi) {
        Write-Host "Using the CareerTwin API already running on port 8000." -ForegroundColor Green
    } else {
        if (Test-PortInUse 8000) {
            throw "Port 8000 is already in use by another service. Stop it or configure that service to use a different port."
        }

        Write-Host "Starting the CareerTwin API..." -ForegroundColor Cyan
        $apiProcess = Start-Process `
            -FilePath $venvPython `
            -ArgumentList @("-m", "uvicorn", "main:app", "--host", "127.0.0.1", "--port", "8000") `
            -WorkingDirectory $backendDir `
            -WindowStyle Hidden `
            -RedirectStandardOutput $apiOut `
            -RedirectStandardError $apiErr `
            -PassThru
        $ownsApiProcess = $true

        $apiReady = $false
        for ($attempt = 0; $attempt -lt 90; $attempt++) {
            if (Test-CareerTwinApi) {
                $apiReady = $true
                break
            }
            if ($apiProcess.HasExited) { break }
            Start-Sleep -Seconds 1
        }

        if (-not $apiReady) {
            $details = @()
            if (Test-Path $apiOut) { $details += Get-Content $apiOut -Tail 30 }
            if (Test-Path $apiErr) { $details += Get-Content $apiErr -Tail 30 }
            if ($details.Count -gt 0) { $details | ForEach-Object { Write-Host $_ } }
            throw "The API did not become healthy on port 8000. Check the backend output above."
        }
    }

    Write-Host "CareerTwin API is ready at http://localhost:8000" -ForegroundColor Green
    Write-Host "Starting Flutter. Use Ctrl+C to stop the app." -ForegroundColor Cyan
    Push-Location $projectRoot
    try {
        if ([string]::IsNullOrWhiteSpace($Device)) {
            & flutter run --no-pub
        } else {
            if ($Device -in @("chrome", "edge", "web-server")) {
                & flutter run -d $Device --web-port 5210 --no-pub
            } else {
                & flutter run -d $Device --no-pub
            }
        }
    } finally {
        Pop-Location
    }
} finally {
    if ($ownsApiProcess -and $apiProcess -and -not $apiProcess.HasExited) {
        Stop-Process -Id $apiProcess.Id -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path $apiOut) { Remove-Item $apiOut -Force -ErrorAction SilentlyContinue }
    if (Test-Path $apiErr) { Remove-Item $apiErr -Force -ErrorAction SilentlyContinue }
}
