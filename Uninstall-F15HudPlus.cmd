@echo off
setlocal
echo Park the car and untick My Vehicle ^> HUD Plus ^> HUD+ Enable before uninstalling.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-F15HudPlus.ps1" -Action Uninstall %*
set "uninstallExit=%ERRORLEVEL%"
pause
exit /b %uninstallExit%
