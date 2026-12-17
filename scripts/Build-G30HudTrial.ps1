[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReferenceRoot,
    [string]$SdkRoot = 'C:/QNX650',
    [string]$HostCompilerBin
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$ref = (Resolve-Path -LiteralPath $ReferenceRoot).Path
$revision = & git -C $ref rev-parse HEAD
if ($LASTEXITCODE -or $revision -ne '7c97af07140ea46ffa0be0f53171f42c56816b7f') {
    throw 'Use the pinned BMW-iDrive6-CarPlay-HUD revision 7c97af07140ea46ffa0be0f53171f42c56816b7f.'
}

$build = Join-Path $root 'out/g30-hud-trial'
$source = Join-Path $build 'reference/src'
$hook = Join-Path $build 'reference/hook/kombi'
[void](New-Item -ItemType Directory -Force -Path $source, $hook)
Copy-Item -LiteralPath (Join-Path $ref 'LICENSE') -Destination (Join-Path $build 'LICENSE-PolyForm-Noncommercial')
foreach ($name in 'hg_ipc.h','hg_kombi.hpp','hg_render.hpp','kombi_defs.hpp') {
    Copy-Item -LiteralPath (Join-Path $ref "src/$name") -Destination $source
}
Copy-Item -Path (Join-Path $ref 'hook/kombi/*.hpp') -Destination $hook

# Retain the screen and sink code and remove the reference route controller.
$nl = [string][char]10
$transport = [IO.File]::ReadAllText((Join-Path $ref 'src/hg_daemon.cpp')).Replace([string][char]13, '')
$end = $transport.IndexOf('// ---- Combined High-Guidance Runtime Controller')
if ($end -lt 0) { throw 'Could not identify the upstream route controller boundary.' }
$transport = $transport.Substring(0, $end) + "#endif$nl"
$transport = $transport.Replace(('    unlink(CP_HG_READY_PATH);' + $nl + '    unlink(CP_HG_PID_PATH);' + $nl), '')
$transport = $transport.Replace('#include "../hook/kombi/kombi_client.hpp"', 'static bool renderTrialFrame(uint8_t*, int, uint16_t, int, char);')
$transport = $transport.Replace('static bool renderTrialFrame', ('#include <stdint.h>' + $nl + 'static bool renderTrialFrame'))
$signature = 'bool present(uint16_t picture_seq, unsigned meta_profile, int inset_w, int inset_h,' + $nl +
    '                 const cp::hg::RenderParams& rp, bool blank_only, const char* log_path)'
if (!$transport.Contains($signature)) { throw 'Could not identify the upstream frame presenter.' }
$transport = $transport.Replace($signature, 'bool present(uint16_t picture_seq, int rpm, char gear, const char* log_path)')
$start = $transport.IndexOf('        if (!cp::hg::renderBackingFrameBgra(')
$end = $transport.IndexOf('            alarm(0);', $start)
$transport = $transport.Substring(0, $start) +
    "        if (!renderTrialFrame((uint8_t*)mem, stride, picture_seq, rpm, gear)) {$nl" +
    $transport.Substring($end)
$transport += '#include "g30_hud_trial.cpp"' + $nl
$translationUnit = Join-Path $source 'trial.cpp'
[IO.File]::WriteAllText($translationUnit, $transport)

if ($HostCompilerBin) {
    $gcc = Join-Path $HostCompilerBin 'gcc.exe'
    $gxx = Join-Path $HostCompilerBin 'g++.exe'
    $cpu = @('-DHUDPLUS_G30_PREVIEW_ONLY')
    $libraries = @()
    $output = Join-Path $build 'hudplus-g30-preview.exe'
} else {
    $env:QNX_HOST = Join-Path $SdkRoot 'host/win32/x86'
    $env:QNX_TARGET = Join-Path $SdkRoot 'target/qnx6'
    $bin = Join-Path $env:QNX_HOST 'usr/bin'
    $gcc = Join-Path $bin 'ntoarmv7-gcc.exe'
    $gxx = Join-Path $bin 'ntoarmv7-g++.exe'
    $cpu = @('-march=armv7-a', '-mfloat-abi=soft')
    $stdlib = Join-Path $env:QNX_TARGET 'armle-v7/lib/gcc/4.4.2/libstdc++.a'
    if (!(Test-Path -LiteralPath $stdlib)) { throw 'QNX static C++ runtime was not found.' }
    $libraries = @($stdlib, '-lsocket', '-lm')
    $output = Join-Path $build 'hudplus-g30-trial'
}
$objects = foreach ($name in 'bitmap','hud','mhud','util') {
    $object = Join-Path $build "$name.o"
    & $gcc @cpu -std=gnu99 -Os -ffunction-sections -fdata-sections -c (Join-Path $root "src/$name.c") -o $object
    if ($LASTEXITCODE) { throw "Compilation failed for $name." }
    $object
}
$trialObject = Join-Path $build 'trial.o'
& $gxx @cpu -std=gnu++98 -Os -ffunction-sections -fdata-sections -I (Join-Path $root 'src') -c $translationUnit -o $trialObject
if ($LASTEXITCODE) { throw 'DisplaySink compilation failed.' }
$linker = if ($HostCompilerBin) { $gxx } else { $gcc }
& $linker @cpu '-Wl,--gc-sections' -static-libgcc $trialObject @objects @libraries -o $output
if ($LASTEXITCODE) { throw 'G30 trial link failed.' }
Get-FileHash -LiteralPath $output
