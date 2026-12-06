@echo off
set "DIR=%~dp0"
powershell -NoProfile -Command "Unblock-File -Path '%DIR%99-importar-laboratorio.ps1'" >nul 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File "%DIR%99-importar-laboratorio.ps1"
