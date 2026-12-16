' SPDX-License-Identifier: MIT
Option Explicit
Dim shell, files, powershell, gui
Set shell = CreateObject("WScript.Shell")
Set files = CreateObject("Scripting.FileSystemObject")
powershell = shell.ExpandEnvironmentStrings("%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe")
gui = files.BuildPath(files.GetParentFolderName(WScript.ScriptFullName), "Install-HudPlusGui.ps1")
shell.Run """" & powershell & """ -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & gui & """", 1, False
