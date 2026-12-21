param(
    [Parameter(Mandatory)][uri]$ApiOrigin,
    [Parameter(Mandatory)][string]$FirebaseWebAppId,
    [Parameter(Mandatory)][string]$FirebaseWebApiKey
)
$ErrorActionPreference = 'Stop'
if (!$ApiOrigin.IsAbsoluteUri -or $ApiOrigin.Scheme -ne 'https' -or
    $ApiOrigin.IsLoopback -or $ApiOrigin.PathAndQuery -ne '/' -or
    $ApiOrigin.Fragment -or $ApiOrigin.UserInfo) {
    throw 'Use the public HTTPS origin of the college API, without /api.'
}
if ($FirebaseWebAppId -notmatch '^1:1017758929444:web:[a-zA-Z0-9]+$') {
    throw 'Use a registered web app ID from the twin-brain-advisor Firebase project.'
}
$api = $ApiOrigin.GetLeftPart([System.UriPartial]::Authority) + '/api'
$health = Invoke-RestMethod -Uri "$api/health" -TimeoutSec 60
if ($health.status -ne 'healthy' -or $health.application -ne 'CareerTwin') {
    throw 'The public API did not return a healthy CareerTwin response.'
}
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    flutter build web --release "--dart-define=API_BASE_URL=$api" "--dart-define=FIREBASE_WEB_APP_ID=$FirebaseWebAppId" "--dart-define=FIREBASE_WEB_API_KEY=$FirebaseWebApiKey"
    if ($LASTEXITCODE -ne 0) { throw 'Student web build failed.' }
} finally {
    Pop-Location
}
