@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Start-F15MostDriveCapture.ps1" %*
set "captureExitCode=%ERRORLEVEL%"
echo.
pause
exit /b %captureExitCode%
