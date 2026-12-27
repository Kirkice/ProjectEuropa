@echo off
setlocal
powershell.exe -NoProfile -File "%~dp0Native\Dlss5\Start-Europa.ps1" %*
if errorlevel 1 (
    pause
    exit /b 1
)
