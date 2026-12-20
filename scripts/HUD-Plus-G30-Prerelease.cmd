@echo off
setlocal
echo HUD Plus G30 automatic prerelease
choice /c IRUQ /m "Install or update (I), read status and logs (R), uninstall (U), quit (Q)"
if errorlevel 4 exit /b 0
if errorlevel 3 goto uninstall
if errorlevel 2 goto run
if errorlevel 1 goto install
exit /b 1

:install
set "hudAction=Install"
goto invoke

:run
set "hudAction=RunInstalled"
goto invoke

:uninstall
set "hudAction=Uninstall"

:invoke
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-G30HudTrial.ps1" -Action "%hudAction%" %*
set "hudExit=%ERRORLEVEL%"
pause
exit /b %hudExit%
