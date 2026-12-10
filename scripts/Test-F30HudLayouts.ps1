[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9.:-]+$')]
    [string]$HeadUnit = '169.254.199.99',
    [switch]$SwapTest,
    [switch]$OverlayTest,
    [switch]$BitmapOverlayTest,
    [switch]$BitmapNoClearTest,
    [switch]$BackgroundNoClearTest
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$worker = Join-Path $repo 'out/f30-hud-layout-preview/hudplus-worker.so'
if (!(Test-Path -LiteralPath $worker -PathType Leaf)) {
    throw 'Build the F30 preview worker first with Build-F15HudPlus.ps1 -F30LayoutPreview.'
}
if ((Read-Host 'With the F30 in Park, factory HUD on, guidance cancelled and custom HUD off, type F30') -cne 'F30') {
    return
}
if (@($SwapTest, $OverlayTest, $BitmapOverlayTest, $BitmapNoClearTest, $BackgroundNoClearTest).Where({ $_ }).Count -gt 1) { throw 'Choose one preview.' }
$testName = if ($BackgroundNoClearTest) { 'background-no-clear' } elseif ($BitmapNoClearTest) { 'bitmap-no-clear' } elseif ($BitmapOverlayTest) { 'bitmap-overlay' }
    elseif ($OverlayTest) { 'overlay' } elseif ($SwapTest) { 'swap' } else { 'layouts' }
$previewMode = if ($BackgroundNoClearTest) { 6 } elseif ($BitmapNoClearTest) { 5 } elseif ($BitmapOverlayTest) { 4 }
    elseif ($OverlayTest) { 3 } elseif ($SwapTest) { 2 } else { 1 }
$log = Join-Path $repo "out/F30-HUD-$testName-$(Get-Date -Format yyyyMMdd-HHmmss).log"
$remote = @'
set -eu
umask 077
test ! -e /var/opt/hmi/data/ID5/Plugins/HUDPlus/on && test ! -e /dev/shmem/hudplus.pid ||
    { echo 'Switch off HUD Plus before running the F30 preview.'; exit 2; }
test ! -e /dev/shmem/nbt-aad-kombi-nav.shown ||
    { echo 'Cancel active Android Auto guidance first.'; exit 2; }
work=/var/opt/hudplus-f30-preview.$$
mkdir "$work"
trap 'rm -r "$work"' 0
trap 'exit 130' 1 2 15
/bin/cat > "$work/preview.so"
test "$(wc -c < "$work/preview.so")" -eq WORKER_SIZE
export LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib
export DSI_IP_ADDRESS=160.48.199.254 DSI_APS_PARTITION_NAME=interaction
SL_MODE=sport SL_DIR="$work" SL_FORCE=0 SP_F30_PREVIEW=PREVIEW_MODE LD_PRELOAD="$work/preview.so" /bin/cat </dev/null
'@
$remote = $remote.Replace('WORKER_SIZE', [string](Get-Item -LiteralPath $worker).Length).
    Replace('PREVIEW_MODE', [string]$previewMode)
$shell = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace([string][char]13, '').Replace("'", "'\''") + "'")
$options = @(
    '-T', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=hmac-sha1,hmac-md5,hmac-sha2-256,hmac-sha2-512',
    '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc', "root@$HeadUnit"
)
$ssh = (Get-Command ssh.exe -CommandType Application).Source
$argument = '"' + $shell.Replace('"', '\"') + '"'
if ($BackgroundNoClearTest) {
    Write-Host 'Enter the head-unit password. The RPM stays fixed while gear and mode change every five seconds.'
} elseif ($BitmapNoClearTest) {
    Write-Host 'Enter the head-unit password. Watch for flashing or old RPM and shift-light pixels staying lit as the sweep falls.'
} elseif ($OverlayTest -or $BitmapOverlayTest) {
    Write-Host 'Enter the head-unit password. Watch the fixed gear 3 and SPORT while the simulated rev band sweeps and shift light flashes.'
} elseif ($SwapTest) {
    Write-Host 'Enter the head-unit password. After the Rev band appears, switch between Comfort and Sport several times while parked.'
    Write-Host 'If no mode change arrives, the preview simulates a mode and RPM change after 10 seconds.'
    Write-Host 'Watch for any blank frame between updates. The test lasts 55 seconds.'
} else {
    Write-Host 'Enter the head-unit password. Watch for wide Rev band, wide Minimal, then compact Rev band.'
    Write-Host 'Accepted previews hold for 14 seconds each. Rejected phases are skipped.'
}
Write-Host "Log: $log"
$process = Start-Process -FilePath $ssh -ArgumentList ($options + $argument) -NoNewWindow -Wait -PassThru -RedirectStandardInput $worker -RedirectStandardOutput $log
Get-Content -LiteralPath $log
if ($process.ExitCode) { throw "F30 preview exited with code $($process.ExitCode)." }
