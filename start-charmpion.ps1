param(
    [switch]$Rebuild,
    [switch]$NoOpen,
    [switch]$BackendOnly
)

$ErrorActionPreference = 'Stop'
$projectRoot = $PSScriptRoot
$logRoot = Join-Path $projectRoot '.local\logs'
New-Item -ItemType Directory -Path $logRoot -Force | Out-Null

function Test-LocalPort([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $client.Connect('127.0.0.1', $Port)
        return $true
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

function Wait-LocalPort([int]$Port) {
    for ($attempt = 0; $attempt -lt 40; $attempt++) {
        if (Test-LocalPort $Port) { return }
        Start-Sleep -Milliseconds 500
    }
    throw "Port $Port did not start. See logs in $logRoot"
}

function Assert-LocalService([string]$Url, [string]$AppName) {
    $health = Invoke-RestMethod -Uri $Url -TimeoutSec 10
    if ($health.app -ne $AppName -or $health.status -ne 'ok') {
        throw "Another application is using $Url"
    }
}

$mysqlExe = Join-Path $projectRoot '.local\mysql-8.4.0-winx64\bin\mysqld.exe'
$mysqlConfig = Join-Path $projectRoot '.local\mysql.ini'
if (-not (Test-Path -LiteralPath $mysqlExe) -or -not (Test-Path -LiteralPath $mysqlConfig)) {
    throw 'Local MySQL is missing. Complete the initial project setup first.'
}
if (-not (Test-LocalPort 3307)) {
    Start-Process -FilePath $mysqlExe -ArgumentList "--defaults-file=`"$mysqlConfig`"" -WorkingDirectory $projectRoot -WindowStyle Hidden | Out-Null
    Wait-LocalPort 3307
}

$nodeExe = (Get-Command node.exe -ErrorAction Stop).Source
if (-not (Test-LocalPort 3000)) {
    Start-Process -FilePath $nodeExe -ArgumentList 'src/server.js' -WorkingDirectory (Join-Path $projectRoot 'backend') -WindowStyle Hidden -RedirectStandardOutput (Join-Path $logRoot 'api.out.log') -RedirectStandardError (Join-Path $logRoot 'api.err.log') | Out-Null
    Wait-LocalPort 3000
}
Assert-LocalService 'http://127.0.0.1:3000/api/v1/health' 'charmpion-api'
$catalog = Invoke-RestMethod -Uri 'http://127.0.0.1:3000/api/v1/products' -TimeoutSec 15
Write-Host ("API ready. Products: " + $catalog.data.Count)
if ($BackendOnly) { return }

$webIndex = Join-Path $projectRoot 'frontend\build\web\index.html'
if ($Rebuild -or -not (Test-Path -LiteralPath $webIndex)) {
    $env:CI = 'true'
    $env:PUB_CACHE = Join-Path $projectRoot '.local\pub-cache'
    Push-Location (Join-Path $projectRoot 'frontend')
    try {
        & (Join-Path $projectRoot '.local\flutter\bin\flutter.bat') build web --dart-define=API_URL=http://localhost:3000/api/v1
        if ($LASTEXITCODE -ne 0) { throw 'Flutter web build failed.' }
    } finally {
        Pop-Location
    }
}

if (-not (Test-LocalPort 8080)) {
    Start-Process -FilePath $nodeExe -ArgumentList 'scripts/serve-web.cjs' -WorkingDirectory $projectRoot -WindowStyle Hidden -RedirectStandardOutput (Join-Path $logRoot 'web.out.log') -RedirectStandardError (Join-Path $logRoot 'web.err.log') | Out-Null
    Wait-LocalPort 8080
}
Assert-LocalService 'http://127.0.0.1:8080/__charmpion_health' 'charmpion-web'
Write-Host 'Charmpion is running: http://localhost:8080' -ForegroundColor Green
if (-not $NoOpen) { Start-Process 'http://localhost:8080' }
