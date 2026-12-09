[CmdletBinding()]
param([string]$SdkRoot = 'C:/QNX650')

$ErrorActionPreference = 'Stop'
$env:QNX_HOST = Join-Path $SdkRoot 'host/win32/x86'
$env:QNX_TARGET = Join-Path $SdkRoot 'target/qnx6'
$bin = Join-Path $env:QNX_HOST 'usr/bin'
$gcc = Join-Path $bin 'ntoarmv7-gcc.exe'
$gxx = Join-Path $bin 'ntoarmv7-g++.exe'
$ld = Join-Path $bin 'ntoarmv7-ld.exe'
$nm = Join-Path $bin 'ntoarmv7-nm.exe'
$build = Join-Path $PSScriptRoot 'out/f15-hud-plus'
$lib = Join-Path $env:QNX_TARGET 'armle-v7/lib'
$cpu = @('-march=armv7-a', '-mfloat-abi=soft')
$flags = $cpu + @(
    '-std=gnu99', '-DF15_QNX_GCC', '-DF15_HUD_PLUS_WORKER', '-ffreestanding', '-fPIC', '-Os',
    '-fvisibility=hidden', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-Wall', '-Wextra', '-Werror',
    '-Wno-missing-field-initializers'
)
$linkFlags = @('-shared', '-z', 'max-page-size=4096', '-z', 'common-page-size=4096', '--hash-style=sysv', '--exclude-libs', 'ALL')
[void](New-Item -ItemType Directory -Force -Path $build)

$objects = foreach ($name in 'qnx','dsi','hud','logic','stages','gate','util','sporthud','bitmap','tvhud','mhud','hudplus','hudplus_compare') {
    $object = Join-Path $build "$name.o"
    & $gcc @flags -c (Join-Path $PSScriptRoot "src/$name.c") -o $object
    if ($LASTEXITCODE) { throw "QNX compilation failed for $name." }
    $object
}
$support = (& $gcc @cpu -print-libgcc-file-name).Trim()
if ($LASTEXITCODE -or !(Test-Path -LiteralPath $support)) { throw 'QNX libgcc was not found.' }
$verifier = $objects[-1]
$workerObjects = $objects[0..($objects.Count - 2)]
$worker = Join-Path $build 'hudplus-worker.so'
$compare = Join-Path $build 'hudplus-compare.so'
& $ld @linkFlags -soname hudplus-worker.so -o $worker @workerObjects $support (Join-Path $lib 'libsocket.so.3') (Join-Path $lib 'libc.so.3')
if ($LASTEXITCODE) { throw 'HUD Plus worker link failed.' }
& $ld @linkFlags -soname hudplus-compare.so -o $compare $verifier (Join-Path $lib 'libc.so.3')
if ($LASTEXITCODE) { throw 'HUD Plus verifier link failed.' }

$plugin = Join-Path $build 'libHUDPlus.so'
$pluginObject = Join-Path $build 'hudplus_plugin.o'
$cppFlags = $flags | Where-Object { $_ -ne '-std=gnu99' }
& $gxx @cppFlags -fno-exceptions -fno-rtti -Wno-unused-parameter -c (Join-Path $PSScriptRoot 'src/hudplus_plugin.cpp') -o $pluginObject
if ($LASTEXITCODE) { throw 'HUD Plus iDrive plugin compilation failed.' }

# Link against the firmware library names without bundling BMW libraries.
$symbols = @(& $nm -u $pluginObject | ForEach-Object {
    if ($_ -match '\sU\s+(_ZN3bmw\w+)$') { $Matches[1] }
})
if ($LASTEXITCODE -or !$symbols.Count) { throw 'Framework imports could not be read.' }
$assembly = @('.text')
foreach ($symbol in $symbols) { $assembly += ".global $symbol", ".type $symbol,%function", "${symbol}: bx lr" }
$stubSource = Join-Path $build 'framework-stubs.s'
$stubObject = Join-Path $build 'framework-stubs.o'
[IO.File]::WriteAllText($stubSource, ($assembly -join [char]10) + [char]10)
& $gcc @cpu -c $stubSource -o $stubObject
if ($LASTEXITCODE) { throw 'Framework stub compilation failed.' }
$framework = Join-Path $build 'libAppFramework.A.so'
& $ld @linkFlags -soname libAppFramework.A.so -o $framework $stubObject
if ($LASTEXITCODE) { throw 'Framework stub link failed.' }
$coreSource = Join-Path $build 'framework-core.s'
$coreObject = Join-Path $build 'framework-core.o'
$core = Join-Path $build 'libCoreFramework.A.so'
[IO.File]::WriteAllText($coreSource, '.text' + [char]10)
& $gcc @cpu -c $coreSource -o $coreObject
if ($LASTEXITCODE) { throw 'CoreFramework stub compilation failed.' }
& $ld @linkFlags -soname libCoreFramework.A.so -o $core $coreObject
if ($LASTEXITCODE) { throw 'CoreFramework stub link failed.' }
& $ld @linkFlags -soname libHUDPlus.so -o $plugin $pluginObject $framework $core $support (Join-Path $lib 'libc.so.3')
if ($LASTEXITCODE) { throw 'HUD Plus iDrive plugin link failed.' }
Get-FileHash -LiteralPath $worker,$plugin,$compare
