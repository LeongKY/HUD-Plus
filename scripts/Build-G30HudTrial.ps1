[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReferenceRoot,
    [Parameter(Mandatory)][string]$NbtAadRoot,
    [string]$SdkRoot = 'C:/QNX650',
    [string]$HostCompilerBin
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$ref = (Resolve-Path -LiteralPath $ReferenceRoot).Path
$nbt = (Resolve-Path -LiteralPath $NbtAadRoot).Path
$revision = & git -C $ref rev-parse HEAD
if ($LASTEXITCODE -or $revision -ne '7c97af07140ea46ffa0be0f53171f42c56816b7f') {
    throw 'Use the pinned BMW-iDrive6-CarPlay-HUD revision 7c97af07140ea46ffa0be0f53171f42c56816b7f.'
}
$nbtRevision = & git -C $nbt rev-parse HEAD
if ($LASTEXITCODE -or $nbtRevision -ne 'e9da2164dae20ac0306600ee33f622084f96ceaf') {
    throw 'Use the pinned NBT-AAD revision e9da2164dae20ac0306600ee33f622084f96ceaf.'
}

$build = Join-Path $root 'out/g30-hud-trial'
$source = Join-Path $build 'reference/src'
$hook = Join-Path $build 'reference/hook/kombi'
$nbtHeaders = Join-Path $source 'nbt-aad'
[void](New-Item -ItemType Directory -Force -Path $source, $hook, $nbtHeaders)
Copy-Item -LiteralPath (Join-Path $ref 'LICENSE') -Destination (Join-Path $build 'LICENSE-PolyForm-Noncommercial')
$nbtLicense = & git -C $nbt show "$($nbtRevision):LICENSE.md"
if ($LASTEXITCODE -or !$nbtLicense) { throw 'Could not read the pinned NBT-AAD license.' }
[IO.File]::WriteAllLines((Join-Path $build 'LICENSE-NBT-AAD.md'), [string[]]$nbtLicense)
foreach ($name in 'hg_ipc.h','hg_kombi.hpp','hg_render.hpp','kombi_defs.hpp') {
    Copy-Item -LiteralPath (Join-Path $ref "src/$name") -Destination $source
}
Copy-Item -Path (Join-Path $ref 'hook/kombi/*.hpp') -Destination $hook
Copy-Item -LiteralPath (Join-Path $ref 'hook/kombi/kombi_client.cpp') -Destination $hook
# Read the three tracked headers from the pinned commit, including with a no-checkout reference.
$headers = @{
    'j29_graph_template.hpp' = 'milestone-7/src/cluster/j29_graph_template.hpp'
    'presentation.hpp' = 'milestone-7/src/cluster/video/native/presentation.hpp'
    'wire.hpp' = 'milestone-7/src/cluster/video/native/wire.hpp'
}
foreach ($name in $headers.Keys) {
    $lines = & git -C $nbt show "$($nbtRevision):$($headers[$name])"
    if ($LASTEXITCODE -or !$lines) { throw "Could not read pinned NBT-AAD header $name." }
    [IO.File]::WriteAllLines((Join-Path $nbtHeaders $name), [string[]]$lines)
}

# Retain the screen and sink code and remove the reference route controller.
$nl = [string][char]10
$transport = [IO.File]::ReadAllText((Join-Path $ref 'src/hg_daemon.cpp')).Replace([string][char]13, '')
$end = $transport.IndexOf('// ---- Combined High-Guidance Runtime Controller')
if ($end -lt 0) { throw 'Could not identify the upstream route controller boundary.' }
$transport = $transport.Substring(0, $end) + "#endif$nl"
$transport = $transport.Replace(('    unlink(CP_HG_READY_PATH);' + $nl + '    unlink(CP_HG_PID_PATH);' + $nl), '')
$transport = $transport.Replace('#include "../hook/kombi/kombi_client.hpp"',
    ('#include <stdint.h>' + $nl + '#include "g30_hud_settings.hpp"' + $nl +
     'static bool renderTrialFrame(uint8_t*, int, uint16_t, int, char, const char*, const G30HudAppearance*);'))
$signature = 'bool present(uint16_t picture_seq, unsigned meta_profile, int inset_w, int inset_h,' + $nl +
    '                 const cp::hg::RenderParams& rp, bool blank_only, const char* log_path)'
if (!$transport.Contains($signature)) { throw 'Could not identify the upstream frame presenter.' }
$transport = $transport.Replace($signature, 'bool present(uint16_t picture_seq, int rpm, char gear, const char* mode, const G30HudAppearance* appearance, const char* log_path)')
$start = $transport.IndexOf('        if (!cp::hg::renderBackingFrameBgra(')
$end = $transport.IndexOf('            alarm(0);', $start)
$transport = $transport.Substring(0, $start) +
    "        if (!renderTrialFrame((uint8_t*)mem, stride, picture_seq, rpm, gear, mode, appearance)) {$nl" +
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
    & $gcc @cpu -DHUDPLUS_G30_MODE_GLYPHS -std=gnu99 -Os -ffunction-sections -fdata-sections -c (Join-Path $root "src/$name.c") -o $object
    if ($LASTEXITCODE) { throw "Compilation failed for $name." }
    $object
}
$trialObject = Join-Path $build 'trial.o'
& $gxx @cpu -std=gnu++98 -Os -ffunction-sections -fdata-sections -I (Join-Path $root 'src') -I $source -I $hook -c $translationUnit -o $trialObject
if ($LASTEXITCODE) { throw 'DisplaySink compilation failed.' }
if (!$HostCompilerBin) {
    $clientObject = Join-Path $build 'kombi_client.o'
    & $gxx @cpu -std=gnu++98 -Os -ffunction-sections -fdata-sections -c (Join-Path $hook 'kombi_client.cpp') -o $clientObject
    if ($LASTEXITCODE) { throw 'Guidance client compilation failed.' }
    $objects += $clientObject
}
$linker = if ($HostCompilerBin) { $gxx } else { $gcc }
& $linker @cpu '-Wl,--gc-sections' -static-libgcc $trialObject @objects @libraries -o $output
if ($LASTEXITCODE) { throw 'G30 trial link failed.' }
Get-FileHash -LiteralPath $output
if (!$HostCompilerBin) {
    & "$PSScriptRoot/Build-F15HudPlus.ps1" -SdkRoot $SdkRoot -G30DataPlugin
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $imageDb = Join-Path $build 'HUDPlusG30_ALL_Images.zip'
    $archive = [IO.Compression.ZipFile]::Open($imageDb, [IO.Compression.ZipArchiveMode]::Update)
    try {
        foreach ($name in '55001.png','55002.png') {
            $existing = $archive.GetEntry($name)
            if ($existing) { $existing.Delete() }
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $root "plugin/images/$name"), $name)
        }
    } finally { $archive.Dispose() }
}
