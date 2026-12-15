@echo off
setlocal
echo Park the car before installing HUD Plus.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-F15HudPlus.ps1" -AutoProfile %*
set "installExit=%ERRORLEVEL%"
pause
exit /b %installExit%
