$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
function Test-PilotApi([string]$base) {
    try {return (Invoke-RestMethod "$base/api/health" -TimeoutSec 4).application -eq 'CareerTwin'} catch {return $false}
}
if (!(Test-PilotApi 'http://127.0.0.1:8000')) {
    $backend=Start-Process powershell.exe -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File run_app.ps1 -Web' -WindowStyle Hidden -PassThru -RedirectStandardOutput private/hosting/app.log -RedirectStandardError private/hosting/app.err
    for ($i=0; $i -lt 120; $i++) {
        if (Test-PilotApi 'http://127.0.0.1:8000') {break}
        if ($backend.HasExited) {throw 'Check private/hosting/app.err'}
        Start-Sleep -Seconds 2
    }
    if (!(Test-PilotApi 'http://127.0.0.1:8000')) {throw 'API did not start'}
}
if ((Get-FileHash private/hosting/cloudflared.exe).Hash -ne '6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264') {throw 'Unexpected tunnel executable'}
$ids = @(Get-Content private/hosting/pids.txt -ErrorAction SilentlyContinue)
if (Test-PilotApi 'http://127.0.0.1:8787') {
    $proxy=Get-CimInstance Win32_Process -Filter "ProcessId = $([int]$ids[0])"
    if (!$proxy -or $proxy.CommandLine -notmatch 'scripts/pilot_proxy\.py') {throw 'Port 8787 is already in use'}
    $proxyId=$proxy.ProcessId
} else {
    $proxy=Start-Process .\backend\.venv\Scripts\python.exe -ArgumentList 'scripts/pilot_proxy.py' -WindowStyle Hidden -PassThru -RedirectStandardError private/hosting/gateway.err
    Start-Sleep -Seconds 2
    if ($proxy.HasExited -or !(Test-PilotApi 'http://127.0.0.1:8787')) {throw 'Gateway failed'}
    $proxyId=$proxy.Id
}
$tunnel=Get-Process -Id ([int]$ids[1]) -ErrorAction SilentlyContinue
if (!$tunnel -or $tunnel.Path -ne (Resolve-Path private/hosting/cloudflared.exe).Path) {
    $tunnel=Start-Process .\private\hosting\cloudflared.exe -ArgumentList 'tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:8787' -WindowStyle Hidden -PassThru -RedirectStandardError private/hosting/tunnel.log
}
$proxyId,$tunnel.Id | Set-Content private/hosting/pids.txt
for ($i=0; $i -lt 30; $i++) {
    Start-Sleep -Seconds 2
    $origin=(Select-String -Path private/hosting/tunnel.log -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com').Matches.Value | Select-Object -Last 1
    if ($origin -and (Test-PilotApi $origin)) {break}
}
if (!$origin -or $i -eq 30) {throw 'Check private/hosting/tunnel.log'}
flutter build web --no-pub --release --no-web-resources-cdn --pwa-strategy=none --no-version-check --dart-define=API_BASE_URL=$origin/api --output=build/pilot/web
if ($LASTEXITCODE) {throw 'Web build failed'}
$ErrorActionPreference='Stop'
if (!(Select-String -LiteralPath build/pilot/web/main.dart.js -SimpleMatch "$origin/api" -Quiet)) {throw 'Unexpected API address in web build'}
if (Get-ChildItem build/pilot/web -File -Recurse -Force | Where-Object Name -Match 'serviceAccount|\.env|\.pem$|\.sqlite|credentials|\.csv$|\.pkl$') {throw 'Unexpected files in web release'}
if ((Invoke-RestMethod "$origin/api/health" -TimeoutSec 15).application -ne "CareerTwin") {throw 'Tunnel not ready'}
Copy-Item scripts/pilot.firebase.json build/pilot/firebase.json -Force
$env:GOOGLE_APPLICATION_CREDENTIALS=(Resolve-Path .\serviceAccountKey.json).Path; $env:XDG_CONFIG_HOME="$PWD\private\hosting\config"; 
$cli = "$env:LOCALAPPDATA\npm-cache\_npx\7750544ccf494d8b\node_modules\.bin\firebase.cmd"
if (!(Test-Path $cli)) {throw 'Firebase CLI missing'}
Push-Location build/pilot
try {
  & $cli deploy --only hosting --project twin-brain-advisor --config firebase.json --non-interactive
  if ($LASTEXITCODE) {throw 'Firebase Hosting deployment failed'}
} finally {Pop-Location}
Write-Host 'Pilot ready at https://careertwinai.web.app'
