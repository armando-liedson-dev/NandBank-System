@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\CONFIAR_CA_WINDOWS.ps1"
echo.
pause
