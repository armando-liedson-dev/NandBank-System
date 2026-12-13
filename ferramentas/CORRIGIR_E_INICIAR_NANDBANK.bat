@echo off
cd /d "%~dp0.."
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0CORRIGIR_E_INICIAR_NANDBANK.ps1"
echo.
pause
