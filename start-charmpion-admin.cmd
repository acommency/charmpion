@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-charmpion.ps1" -Admin %*
if errorlevel 1 pause
