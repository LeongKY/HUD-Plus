@echo off
setlocal
echo HUD Plus F30 / F15 / F34 6WB - standalone parked test v1.1.0-6wb.5
echo First use: D to check terminals, I to install, restart iDrive, then S to check data.
echo Already installed 6wb.4? Use S first. No reinstall is needed.
choice /c DISRTUQ /m "[D]iagnostic [I]nstall [S]tatus [R]ev band [T]ry minimal [U]ninstall [Q]uit"
if errorlevel 7 exit /b
if errorlevel 6 goto remove
if errorlevel 5 goto minimal
if errorlevel 4 goto rev
if errorlevel 3 goto status
if errorlevel 2 goto install
if errorlevel 1 goto scan
exit /b 1
:scan
call "%~dp0Diagnostic\Run-F15-6WBProbe.cmd" %*
exit /b %errorlevel%
:rev
call "%~dp0Run-F-Series-6WBTrial.cmd" %*
exit /b %errorlevel%
:minimal
call "%~dp0Run-F-Series-6WBTrial.cmd" -Layout Minimal %*
exit /b %errorlevel%
:remove
set "action=Uninstall"
goto run
:install
set "action=Install"
goto run
:status
set "action=Status"
:run
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp06WB.ps1" -Action %action% %*
set "rc=%errorlevel%"
pause
exit /b %rc%
