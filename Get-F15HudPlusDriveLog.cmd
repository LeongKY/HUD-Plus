@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Get-F15HudPlusDriveLog.ps1" %*
set "logExit=%ERRORLEVEL%"
pause
exit /b %logExit%
