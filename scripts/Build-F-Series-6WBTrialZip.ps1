[CmdletBinding()]
param([string]$SdkRoot = 'C:/QNX650')

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
& (Join-Path $PSScriptRoot 'Build-F15HudPlus.ps1') -SdkRoot $SdkRoot -FSeries6WBTrial
& (Join-Path $PSScriptRoot 'Build-F15-6WBProbe.ps1') -SdkRoot $SdkRoot
$package = Join-Path $repo 'out/HUD-Plus-F34-6WB-v1.1.0-f34.1-Parked-Test'
[void](New-Item -ItemType Directory -Force -Path $package)
Copy-Item -LiteralPath (Join-Path $repo 'out/f-series-6wb-trial-worker/hudplus-worker.so') -Destination (Join-Path $package 'hudplus-6wb-trial.so')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Run-F-Series-6WBTrial.ps1'), (Join-Path $PSScriptRoot 'Run-F-Series-6WBTrial.cmd') -Destination $package
Copy-Item -LiteralPath (Join-Path $repo 'docs/F-Series-6WB-Parked-Trial.md') -Destination (Join-Path $package 'README.md')
Copy-Item -LiteralPath (Join-Path $repo 'out/HUD-Plus-F34-6WB-Diagnostic') -Recurse -Force -Destination $package
$zip = Join-Path $repo 'out/HUD-Plus-F34-6WB-v1.1.0-f34.1-Parked-Test.zip'
Compress-Archive -LiteralPath $package -DestinationPath $zip -Force
Get-FileHash -LiteralPath $zip
