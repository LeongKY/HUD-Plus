[CmdletBinding()]
param(
    [string]$SdkRoot = 'C:/QNX650',
    [switch]$ShiftLightPreview,
    [switch]$F30LayoutPreview,
    [switch]$F30HudPlus,
    [switch]$RevBandRefreshTest,
    [switch]$RevBandRecoveryTest,
    [switch]$G30DataPlugin,
    [switch]$FSeries6WBTrial
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$env:QNX_HOST = Join-Path $SdkRoot 'host/win32/x86'
$env:QNX_TARGET = Join-Path $SdkRoot 'target/qnx6'
$bin = Join-Path $env:QNX_HOST 'usr/bin'
$gcc = Join-Path $bin 'ntoarmv7-gcc.exe'
$gxx = Join-Path $bin 'ntoarmv7-g++.exe'
$ld = Join-Path $bin 'ntoarmv7-ld.exe'
$nm = Join-Path $bin 'ntoarmv7-nm.exe'
if (@($ShiftLightPreview, $F30LayoutPreview, $F30HudPlus, $RevBandRefreshTest, $RevBandRecoveryTest, $G30DataPlugin, $FSeries6WBTrial).Where({ $_ }).Count -gt 1) {
    throw 'Choose one build target.'
}
$output = if ($G30DataPlugin) { 'out/g30-hud-trial' }
    elseif ($FSeries6WBTrial) { 'out/f-series-6wb-trial-worker' }
    elseif ($RevBandRecoveryTest) { 'out/f15-rev-band-recovery-test' }
    elseif ($RevBandRefreshTest) { 'out/f15-rev-band-refresh-test' }
    elseif ($F30LayoutPreview) { 'out/f30-hud-layout-preview' }
    elseif ($F30HudPlus) { 'out/f30-hud-plus' }
    elseif ($ShiftLightPreview) { 'out/f15-shift-light-preview' }
    else { 'out/f15-hud-plus' }
$build = Join-Path $repoRoot $output
$scratch = Join-Path $build 'intermediate'
$lib = Join-Path $env:QNX_TARGET 'armle-v7/lib'
$cpu = @('-march=armv7-a', '-mfloat-abi=soft')
$flags = $cpu + @(
    '-std=gnu99', '-DF15_QNX_GCC', '-DF15_HUD_PLUS_WORKER', '-ffreestanding', '-fPIC', '-Os',
    '-fvisibility=hidden', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-Wall', '-Wextra', '-Werror',
    '-Wno-missing-field-initializers'
)
if ($ShiftLightPreview) { $flags += '-DF15_SHIFT_LIGHT_PREVIEW' }
if ($F30LayoutPreview) { $flags += '-DF30_HUD_LAYOUT_PREVIEW' }
if ($F30HudPlus) { $flags += '-DF30_HUD_PLUS_WORKER' }
if ($FSeries6WBTrial) { $flags += '-DF_SERIES_6WB_TRIAL' }
if ($RevBandRefreshTest -or $RevBandRecoveryTest) { $flags += '-DF15_REV_BAND_REFRESH_TEST' }
if ($RevBandRecoveryTest) { $flags += '-DF15_REV_BAND_RECOVERY_TEST' }
$linkFlags = @('-shared', '-z', 'max-page-size=4096', '-z', 'common-page-size=4096', '--hash-style=sysv', '--exclude-libs', 'ALL')
[void](New-Item -ItemType Directory -Force -Path $scratch)

$support = (& $gcc @cpu -print-libgcc-file-name).Trim()
if ($LASTEXITCODE -or !(Test-Path -LiteralPath $support)) { throw 'QNX libgcc was not found.' }
if (!$G30DataPlugin) {
    $objects = foreach ($name in 'qnx','dsi','hud','logic','stages','gate','util','sporthud','bitmap','tvhud','mhud','hudplus') {
        $object = Join-Path $scratch "$name.o"
        & $gcc @flags -c (Join-Path $repoRoot "src/$name.c") -o $object
        if ($LASTEXITCODE) { throw "QNX compilation failed for $name." }
        $object
    }
    $worker = Join-Path $build 'hudplus-worker.so'
    & $ld @linkFlags -soname hudplus-worker.so -o $worker @objects $support (Join-Path $lib 'libsocket.so.3') (Join-Path $lib 'libc.so.3')
    if ($LASTEXITCODE) { throw 'HUD Plus worker link failed.' }
    if ($ShiftLightPreview -or $F30LayoutPreview -or $RevBandRefreshTest -or $RevBandRecoveryTest -or $FSeries6WBTrial) {
        Get-FileHash -LiteralPath $worker
        return
    }
}

$pluginName = if ($G30DataPlugin) { 'libHUDPlusG30.so' } else { 'libHUDPlus.so' }
$plugin = Join-Path $build $pluginName
$pluginObject = Join-Path $scratch 'hudplus_plugin.o'
$cppFlags = $flags | Where-Object { $_ -ne '-std=gnu99' }
if ($G30DataPlugin) {
    $cppFlags += @('-DHUDPLUS_G30_CDS', '-ffunction-sections', '-fdata-sections', '-Wno-unused-function', '-Wno-unused-variable')
    $linkFlags += '--gc-sections'
}
& $gxx @cppFlags -fno-exceptions -fno-rtti -Wno-unused-parameter -c (Join-Path $repoRoot 'src/hudplus_plugin.cpp') -o $pluginObject
if ($LASTEXITCODE) { throw 'HUD Plus iDrive plugin compilation failed.' }

# Link against the firmware library names without bundling BMW libraries.
$symbols = @(& $nm -u $pluginObject | ForEach-Object {
    if ($_ -match '\sU\s+(_ZN3bmw\w+)$') { $Matches[1] }
})
if ($LASTEXITCODE -or !$symbols.Count) { throw 'Framework imports could not be read.' }
$assembly = @('.text')
foreach ($symbol in $symbols) { $assembly += ".global $symbol", ".type $symbol,%function", "${symbol}: bx lr" }
$stubSource = Join-Path $scratch 'framework-stubs.s'
$stubObject = Join-Path $scratch 'framework-stubs.o'
[IO.File]::WriteAllText($stubSource, ($assembly -join [char]10) + [char]10)
& $gcc @cpu -c $stubSource -o $stubObject
if ($LASTEXITCODE) { throw 'Framework stub compilation failed.' }
$framework = Join-Path $scratch 'libAppFramework.A.so'
& $ld @linkFlags -soname libAppFramework.A.so -o $framework $stubObject
if ($LASTEXITCODE) { throw 'Framework stub link failed.' }
$coreSource = Join-Path $scratch 'framework-core.s'
$coreObject = Join-Path $scratch 'framework-core.o'
$core = Join-Path $scratch 'libCoreFramework.A.so'
[IO.File]::WriteAllText($coreSource, '.text' + [char]10)
& $gcc @cpu -c $coreSource -o $coreObject
if ($LASTEXITCODE) { throw 'CoreFramework stub compilation failed.' }
& $ld @linkFlags -soname libCoreFramework.A.so -o $core $coreObject
if ($LASTEXITCODE) { throw 'CoreFramework stub link failed.' }
& $ld @linkFlags -soname $pluginName -o $plugin $pluginObject $framework $core $support (Join-Path $lib 'libc.so.3')
if ($LASTEXITCODE) { throw 'HUD Plus iDrive plugin link failed.' }
if ($worker) { Get-FileHash -LiteralPath $worker }
Get-FileHash -LiteralPath $plugin
