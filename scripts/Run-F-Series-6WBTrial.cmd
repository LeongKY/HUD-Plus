@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Run-F-Series-6WBTrial.ps1" %*
if errorlevel 1 (set "trialExit=1") else (set "trialExit=0")
pause
exit /b %trialExit%
