@echo off
setlocal
if "%~1"=="" goto gui
echo Park the car before installing HUD Plus.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-F15HudPlus.ps1" -AutoProfile %*
set "installExit=%ERRORLEVEL%"
if not defined HUDPLUS_GUI_CHILD pause
exit /b %installExit%

:gui
start "" "%SystemRoot%\System32\wscript.exe" "%~dp0Install-HudPlus.vbs"
exit /b %ERRORLEVEL%
