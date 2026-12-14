param([switch]$Rebuild, [string]$AvdName = '')

$ErrorActionPreference = 'Stop'
$projectRoot = $PSScriptRoot
$env:JAVA_HOME = Join-Path $projectRoot '.local\jdk21'
$env:ANDROID_HOME = Join-Path $projectRoot '.local\android-sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:ANDROID_USER_HOME = Join-Path $projectRoot '.local\android-user'
$env:ANDROID_AVD_HOME = Join-Path $projectRoot '.local\avd'
$env:GRADLE_USER_HOME = Join-Path $projectRoot '.local\gradle'
$env:PUB_CACHE = Join-Path $projectRoot '.local\pub-cache'
$env:CI = 'true'
$env:Path = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\platform-tools;$env:Path"
$adb = Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'
$emulator = Join-Path $env:ANDROID_HOME 'emulator\emulator.exe'
$apk = Join-Path $projectRoot 'frontend\build\app\outputs\flutter-apk\app-debug.apk'
$device = 'emulator-5554'
if (-not $AvdName) {
    $AvdName = if (Test-Path -LiteralPath (Join-Path $env:ANDROID_AVD_HOME 'Charmpion_Google.ini')) { 'Charmpion_Google' } else { 'Charmpion' }
}

# Also serves the admin web app, opened from the shop app by admin accounts.
& (Join-Path $projectRoot 'start-charmpion.ps1') -NoOpen

if ($Rebuild -or -not (Test-Path -LiteralPath $apk)) {
    Push-Location (Join-Path $projectRoot 'frontend')
    # Build warnings go to stderr; when output is redirected, PowerShell would
    # otherwise stop on them. The exit code decides whether the build failed.
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & (Join-Path $projectRoot '.local\flutter\bin\flutter.bat') build apk --debug --dart-define=API_URL=http://10.0.2.2:3000/api/v1 --dart-define=ADMIN_URL=http://10.0.2.2:8081
        if ($LASTEXITCODE -ne 0) { throw 'Android build failed.' }
    } finally {
        $ErrorActionPreference = $previousPreference
        Pop-Location
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $env:ANDROID_AVD_HOME "$AvdName.ini"))) {
    throw "The Android virtual device $AvdName has not been created yet."
}
# adb reports starting its server on stderr, which would stop this script
# when its output is redirected; start it first, ignoring that message.
$previousPreference = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
& $adb start-server *> $null
$ErrorActionPreference = $previousPreference
$connected = & $adb devices
if ($connected -match '^emulator-5554\s+device\s*$') {
    $runningAvd = (& $adb -s $device emu avd name | Select-Object -First 1).Trim()
    if ($runningAvd -ne $AvdName) {
        if ($runningAvd -notin @('Charmpion', 'Charmpion_Google')) {
            throw "Port 5554 is used by another emulator ($runningAvd). Close it before opening Charmpion."
        }
        & $adb -s $device emu kill | Out-Null
        for ($attempt = 0; $attempt -lt 30; $attempt++) {
            Start-Sleep -Milliseconds 500
            $connected = & $adb devices
            if (-not ($connected -match '^emulator-5554\s')) { break }
        }
        if ($connected -match '^emulator-5554\s') { throw 'The previous Charmpion emulator is still closing. Try again shortly.' }
    }
}
$emulatorProcess = $null
if (-not ($connected -match '^emulator-5554\s')) {
    $avdConfigPath = Join-Path $env:ANDROID_AVD_HOME "$AvdName.avd\config.ini"
    $avdConfig = Get-Content -LiteralPath $avdConfigPath -Raw
    if ($avdConfig -match '(?m)^hw\.keyboard\s*=') {
        $avdConfig = $avdConfig -replace '(?m)^hw\.keyboard\s*=.*$', 'hw.keyboard=yes'
    } else {
        $avdConfig += "`r`nhw.keyboard=yes`r`n"
    }
    [IO.File]::WriteAllText($avdConfigPath, $avdConfig, [Text.UTF8Encoding]::new($false))
    $emulatorProcess = Start-Process -FilePath $emulator -ArgumentList "-avd $AvdName -port 5554 -memory 1536 -cores 2 -no-boot-anim -no-snapshot -netdelay none -netspeed full" -WorkingDirectory $projectRoot -WindowStyle Normal -PassThru -RedirectStandardOutput (Join-Path $projectRoot '.local\logs\emulator.out.log') -RedirectStandardError (Join-Path $projectRoot '.local\logs\emulator.err.log')
}

Write-Host 'Waiting for Android emulator to finish booting...'
$booted = $false
for ($attempt = 0; $attempt -lt 180; $attempt++) {
    if ($emulatorProcess -and $emulatorProcess.HasExited) {
        throw 'Android emulator exited. Check .local\logs\emulator.out.log and emulator.err.log.'
    }
    $devices = & $adb devices
    if ($devices -match '^emulator-5554\s+device\s*$') {
        $boot = & $adb -s $device shell getprop sys.boot_completed
        if ("$boot".Trim() -eq '1') { $booted = $true; break }
    }
    Start-Sleep -Seconds 2
}
if (-not $booted) {
    throw 'Android emulator did not boot. Check .local\logs\emulator.err.log.'
}

& $adb -s $device shell settings put secure stylus_handwriting_enabled 0
& $adb -s $device shell settings put secure show_ime_with_hard_keyboard 1
& $adb -s $device install -r $apk
if ($LASTEXITCODE -ne 0) { throw 'Could not install Charmpion on the emulator.' }
& $adb -s $device shell input keyevent 82
& $adb -s $device shell am start -n com.example.charmpion/.MainActivity
if ($LASTEXITCODE -ne 0) { throw 'Could not open Charmpion.' }
Write-Host 'Charmpion is open in the Android emulator.' -ForegroundColor Green

$emulatorWindow = Get-Process -Name qemu-system-x86_64 -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq "Android Emulator - ${AvdName}:5554" } | Select-Object -First 1
if ($emulatorWindow) {
    if (-not ('CharmpionNativeWindow' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CharmpionNativeWindow {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr handle);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr handle, int command);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr handle, int x, int y, int width, int height, bool repaint);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int metric);
}
'@
    }
    $windowHeight = [Math]::Min(900, [CharmpionNativeWindow]::GetSystemMetrics(1) - 100)
    [CharmpionNativeWindow]::ShowWindow($emulatorWindow.MainWindowHandle, 9) | Out-Null
    [CharmpionNativeWindow]::MoveWindow($emulatorWindow.MainWindowHandle, 40, 30, [int]($windowHeight * 0.5 + 65), $windowHeight, $true) | Out-Null
    [CharmpionNativeWindow]::SetForegroundWindow($emulatorWindow.MainWindowHandle) | Out-Null
}
