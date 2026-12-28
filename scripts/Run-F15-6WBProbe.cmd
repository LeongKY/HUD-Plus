@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Run-F15-6WBProbe.ps1" %*
if errorlevel 1 (set "probeExit=1") else (set "probeExit=0")
pause
exit /b %probeExit%
