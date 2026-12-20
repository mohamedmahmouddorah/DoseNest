param(
  [string]$AppKey = $env:DOSE_NEST_APP_KEY,
  [string]$BaseUrl = $env:DOSE_NEST_BASE_URL,
  [int]$Port = 5911,
  [string]$Device = 'chrome'
)

$ErrorActionPreference = 'Stop'

# Local secrets are kept out of Git via .gitignore.
$envFile = Join-Path $PSScriptRoot 'dosenest.env'
if (Test-Path $envFile) {
  foreach ($line in Get-Content $envFile) {
    if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
      $name = $Matches[1]
      $value = $Matches[2]
      if ($name -eq 'DOSE_NEST_APP_KEY' -and [string]::IsNullOrWhiteSpace($AppKey)) {
        $AppKey = $value
      }
      if ($name -eq 'DOSE_NEST_BASE_URL' -and [string]::IsNullOrWhiteSpace($BaseUrl)) {
        $BaseUrl = $value
      }
      if ($name -eq 'DOSE_NEST_WEB_PORT' -and $Port -eq 5911) {
        $Port = [int]$value
      }
    }
  }
}

if ([string]::IsNullOrWhiteSpace($AppKey)) {
  $AppKey = Read-Host -Prompt 'DOSE_NEST_APP_KEY'
}
if ([string]::IsNullOrWhiteSpace($BaseUrl)) {
  $BaseUrl = 'https://dose-nest-api.cloider.app'
}

$proxy = $null

function Test-Proxy {
  # Invoke-WebRequest can hang behind a system proxy even for localhost, so
  # use WebRequest directly with the proxy disabled.
  try {
    $request = [System.Net.WebRequest]::Create('http://127.0.0.1:8090/api/health')
    $request.Proxy = $null
    $request.Timeout = 2000
    $response = $request.GetResponse()
    $status = [int]$response.StatusCode
    $response.Close()
    return $status -eq 200
  } catch {
    return $false
  }
}

# Reuse an already-running proxy, otherwise start a fresh one and wait until
# it answers /api/health so Flutter never launches against a dead endpoint.
if (Test-Proxy) {
  Write-Host 'Reusing the API proxy already running on port 8090.'
} else {
  $proxy = Start-Process `
    -FilePath 'dart' `
    -ArgumentList @('tool/api_proxy.dart', "--base=$BaseUrl") `
    -WorkingDirectory $PSScriptRoot `
    -PassThru `
    -WindowStyle Hidden

  $healthy = $false
  for ($i = 0; $i -lt 20; $i++) {
    if (Test-Proxy) { $healthy = $true; break }
    if ($proxy.HasExited) { break }
    Start-Sleep -Milliseconds 500
  }

  if (-not $healthy) {
    if ($proxy -and -not $proxy.HasExited) { Stop-Process -Id $proxy.Id -Force }
    Write-Host 'The API proxy failed to start on http://localhost:8090. Is another process using that port, or is "dart" missing from PATH?' -ForegroundColor Red
    exit 1
  }
  Write-Host 'API proxy is healthy on http://localhost:8090.'
}

try {
  flutter run `
    -d $Device `
    --web-port=$Port `
    --dart-define="DOSE_NEST_APP_KEY=$AppKey" `
    --dart-define="DOSE_NEST_BASE_URL=http://localhost:8090"
} finally {
  if ($proxy -and -not $proxy.HasExited) {
    Stop-Process -Id $proxy.Id -Force
  }
}
