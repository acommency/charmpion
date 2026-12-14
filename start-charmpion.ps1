param(
    [switch]$Rebuild,
    [switch]$NoOpen,
    [switch]$BackendOnly,
    [switch]$Admin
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

# Two web apps from one Flutter project: the shop (lib/main.dart, port 8080)
# and the admin app (lib/main_admin.dart, port 8081). Icon fonts are not
# subset because Windows Smart App Control blocks Flutter's font-subset tool.
$flutter = Join-Path $projectRoot '.local\flutter\bin\flutter.bat'
$frontend = Join-Path $projectRoot 'frontend'
$builds = @(
    @{ Index = Join-Path $frontend 'build\web\index.html'; Arguments = @('build', 'web', '--no-tree-shake-icons', '--dart-define=API_URL=http://localhost:3000/api/v1', '--dart-define=ADMIN_URL=http://localhost:8081') },
    @{ Index = Join-Path $frontend 'build\web_admin\index.html'; Arguments = @('build', 'web', '--no-tree-shake-icons', '-t', 'lib/main_admin.dart', '-o', (Join-Path $frontend 'build\web_admin'), '--dart-define=API_URL=http://localhost:3000/api/v1', '--dart-define=SHOP_URL=http://localhost:8080') }
)
foreach ($build in $builds) {
    if ($Rebuild -or -not (Test-Path -LiteralPath $build.Index)) {
        $env:CI = 'true'
        $env:PUB_CACHE = Join-Path $projectRoot '.local\pub-cache'
        Push-Location $frontend
        # Build warnings go to stderr; when output is redirected, PowerShell would
        # otherwise stop on them. The exit code decides whether the build failed.
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $flutter @($build.Arguments)
            if ($LASTEXITCODE -ne 0) { throw 'Flutter web build failed.' }
        } finally {
            $ErrorActionPreference = $previousPreference
            Pop-Location
        }
    }
}

# A web server started before the admin app existed serves only the shop;
# restart it so that it serves both.
if ((Test-LocalPort 8080) -and -not (Test-LocalPort 8081)) {
    $listener = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($listener) {
        $process = Get-CimInstance Win32_Process -Filter "ProcessId = $($listener.OwningProcess)"
        if ($process.CommandLine -like '*serve-web.cjs*') {
            Stop-Process -Id $listener.OwningProcess -Confirm:$false
            for ($attempt = 0; $attempt -lt 20 -and (Test-LocalPort 8080); $attempt++) { Start-Sleep -Milliseconds 250 }
        }
    }
}
if (-not (Test-LocalPort 8080)) {
    Start-Process -FilePath $nodeExe -ArgumentList 'scripts/serve-web.cjs' -WorkingDirectory $projectRoot -WindowStyle Hidden -RedirectStandardOutput (Join-Path $logRoot 'web.out.log') -RedirectStandardError (Join-Path $logRoot 'web.err.log') | Out-Null
    Wait-LocalPort 8080
    Wait-LocalPort 8081
}
Assert-LocalService 'http://127.0.0.1:8080/__charmpion_health' 'charmpion-web'
Assert-LocalService 'http://127.0.0.1:8081/__charmpion_health' 'charmpion-admin'
Write-Host 'Charmpion is running: http://localhost:8080' -ForegroundColor Green
Write-Host 'Admin: http://localhost:8081' -ForegroundColor Green
if (-not $NoOpen) { Start-Process $(if ($Admin) { 'http://localhost:8081' } else { 'http://localhost:8080' }) }
