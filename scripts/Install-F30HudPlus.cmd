@echo off
setlocal
echo Park the F30 and turn off any HUD overlay before installing or updating.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-F15HudPlus.ps1" -Vehicle F30 %*
set "installExit=%ERRORLEVEL%"
pause
exit /b %installExit%
