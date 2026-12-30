[CmdletBinding()]
param([string]$SdkRoot = 'C:/QNX650')

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$env:QNX_HOST = Join-Path $SdkRoot 'host/win32/x86'
$env:QNX_TARGET = Join-Path $SdkRoot 'target/qnx6'
$bin = Join-Path $env:QNX_HOST 'usr/bin'
$lib = Join-Path $env:QNX_TARGET 'armle-v7/lib'
$gcc = Join-Path $bin 'ntoarmv7-gcc.exe'
$ld = Join-Path $bin 'ntoarmv7-ld.exe'
$work = Join-Path $repo 'out/f15-6wb-probe-build'
$package = Join-Path $repo 'out/HUD-Plus-6WB-Auto-Diagnostic'
[void](New-Item -ItemType Directory -Force -Path $work, $package)

$cpu = @('-march=armv7-a', '-mfloat-abi=soft')
$flags = $cpu + @('-DF15_QNX_GCC', '-std=gnu99', '-ffreestanding', '-fPIC', '-Os',
    '-fvisibility=hidden', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
    '-ffunction-sections', '-fdata-sections', '-Wall', '-Wextra', '-Werror')
$support = (& $gcc @cpu -print-libgcc-file-name).Trim()
if ($LASTEXITCODE -or !(Test-Path -LiteralPath $support)) { throw 'QNX libgcc was not found.' }
$objects = foreach ($name in 'f15_6wb_probe','dsi','qnx') {
    $object = Join-Path $work "$name.o"
    & $gcc @flags -c (Join-Path $repo "src/$name.c") -o $object
    if ($LASTEXITCODE) { throw "QNX compilation failed for $name." }
    $object
}
$probe = Join-Path $package 'hudplus-f15-6wb-probe.so'
& $ld -shared --gc-sections -z max-page-size=4096 -z common-page-size=4096 --hash-style=sysv `
    -soname hudplus-f15-6wb-probe.so -o $probe @objects $support (Join-Path $lib 'libc.so.3')
if ($LASTEXITCODE) { throw 'QNX probe link failed.' }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Run-F15-6WBProbe.ps1'), (Join-Path $PSScriptRoot 'Run-F15-6WBProbe.cmd') -Destination $package
Copy-Item -LiteralPath (Join-Path $repo 'docs/F15-6WB-Diagnostic.md') -Destination (Join-Path $package 'README.md')
Copy-Item -LiteralPath (Join-Path $repo 'LICENSE'), (Join-Path $repo 'NOTICE'), (Join-Path $repo 'LICENSES') -Recurse -Force -Destination $package
$zip = Join-Path $repo 'out/HUD-Plus-6WB-Auto-Diagnostic.zip'
Compress-Archive -LiteralPath $package -DestinationPath $zip -Force
Get-FileHash -LiteralPath $zip
