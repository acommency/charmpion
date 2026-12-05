@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-charmpion-android.ps1" %*
if errorlevel 1 pause
