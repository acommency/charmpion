$ErrorActionPreference = 'Stop'
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Chưa tìm thấy Flutter trong PATH. Cài Flutter stable và Android Studio trước.' }
Set-Location $PSScriptRoot
if (-not (Test-Path 'android')) { flutter create --platforms=android . }
flutter pub get
Write-Host 'Charmpion đã sẵn sàng. Chạy flutter run để mở trên emulator/điện thoại.'
