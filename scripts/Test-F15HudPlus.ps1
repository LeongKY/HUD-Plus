[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9.:-]+$')][string]$HeadUnit = '169.254.199.99',
    [ValidateRange(15, 900)][int]$Seconds = 360,
    [ValidateSet('Above','Below')][string]$ShiftLight,
    [switch]$MinimalHud,
    [ValidateRange(2000, 6500)][int]$ShiftRpm,
    [switch]$AASessionPriority,
    [switch]$ReplacePreview
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$worker = Join-Path $repoRoot 'out/f15-hud-plus/hudplus-worker.so'
$run = if ($ReplacePreview) { 'handoff' } else { 'parked' }
$shiftLightY = 0
if ($MinimalHud -and $ShiftLight) { throw 'Choose either -MinimalHud or -ShiftLight.' }
if ($ShiftLight -or $MinimalHud) {
    & (Join-Path $PSScriptRoot 'Build-F15HudPlus.ps1') -ShiftLightPreview
    $worker = Join-Path $repoRoot 'out/f15-shift-light-preview/hudplus-worker.so'
    $run = if ($MinimalHud) { 'minimal-hud' } else { 'shift-light-' + $ShiftLight.ToLowerInvariant() }
    if ($ShiftLight) { $shiftLightY = if ($ShiftLight -eq 'Above') { 18 } else { 65 } }
    if (!$PSBoundParameters.ContainsKey('Seconds')) { $Seconds = 32 }
}
$log = Join-Path $repoRoot "F15-HUD-Plus-$run.transfer"
$errors = Join-Path $repoRoot "F15-HUD-Plus-$run-errors.log"
if (!(Test-Path -LiteralPath $worker)) { throw "HUD Plus worker is missing: $worker" }
$remote = @'
set -eu
umask 077
P=/var/opt/hmi/data/ID5/Plugins/HUDPlus
R=/var/opt/hud-plus-preview.$$
test -f "$P/HUDPlus.manifest" || { echo 'Install HUD Plus before running this preview.' >&2; exit 2; }
test ! -e "$P/on" || { echo "Turn off the existing HUD switch first" >&2; exit 2; }
if [ 'REPLACE_PREVIEW' = 1 ] && [ -f /dev/shmem/hudplus.pid ]; then
    pid=$(cat /dev/shmem/hudplus.pid)
    case "$pid" in ''|0|*[!0-9]*) exit 2 ;; esac
    for previous in /var/opt/hud-plus-preview.*/events.log; do
        if [ -f "$previous" ] && grep "worker $pid: HUD Plus .*F15 service started" "$previous" >/dev/null; then
            kill -TERM "$pid"
            sleep 2
            break
        fi
    done
fi
test ! -e /dev/shmem/hudplus.pid || { echo 'A HUD Plus worker already has a PID file.' >&2; exit 2; }
mkdir "$R"
child=
finish() {
    if [ -n "$child" ]; then
        kill -TERM "$child" 2>/dev/null || :
        wait "$child" || :
    fi
    rm -r "$R"
}
trap finish 0
trap 'exit 130' 1 2 15
cat > "$R/hudplus-worker.so"
test "$(wc -c < "$R/hudplus-worker.so")" -eq WORKER_SIZE
ls -la "$P"
echo ==RESET==
ls -l /opt/core/bin/OnOffDSICommander /opt/car/bin/OnOffDSICommander /net/hu-jacinto/opt/car/bin/OnOffDSICommander 2>/dev/null || :
echo ==AA==
ls -l /var/opt/aa/kombi-nav /dev/shmem/nbt-aad-kombi-nav.shown 2>/dev/null || :
echo ==HUD-PLUS-PREVIEW==
echo 'Initial Android Auto state:'
cat /dev/shmem/nbt-aad-state 2>/dev/null || :
: > "$R/on"
if [ PREVIEW_LIGHT_ROW -gt 0 ]; then
    if [ SHIFT_LIGHT_RPM -gt 0 ]; then
        echo SHIFT_LIGHT_RPM > "$R/shift-rpm"
    elif [ -r "$P/shift-rpm" ]; then
        cat "$P/shift-rpm" > "$R/shift-rpm"
    fi
fi
if [ 'AA_SESSION_PRIORITY' = 1 ]; then
    : > "$R/aa-session-priority"
fi
export LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib
export DSI_IP_ADDRESS=160.48.199.254 DSI_APS_PARTITION_NAME=interaction
SL_MODE=service SL_DIR="$R" SL_FORCE=0 SP_F15_SHIFT_LIGHT_Y=PREVIEW_LIGHT_ROW SP_F15_MINIMAL_PREVIEW=PREVIEW_MINIMAL_HUD LD_PRELOAD="$R/hudplus-worker.so" /bin/cat </dev/null &
child=$!
count=0
aa_state=
while kill -0 "$child" 2>/dev/null && [ "$count" -lt PREVIEW_SECONDS ]; do
    current_state=$(cat /dev/shmem/nbt-aad-state 2>/dev/null || :)
    if [ "$current_state" != "$aa_state" ]; then
        echo "Android Auto connection state: $current_state"
        aa_state=$current_state
    fi
    sleep 1
    count=$((count+1))
done
echo 'HUD Plus preview ended'
if kill -0 "$child" 2>/dev/null; then
    kill -TERM "$child"
fi
wait "$child"
child=
'@
$remote = $remote.Replace('WORKER_SIZE', [string](Get-Item -LiteralPath $worker).Length).
    Replace('PREVIEW_SECONDS', [string]$Seconds).Replace('AA_SESSION_PRIORITY', [string][int]$AASessionPriority.IsPresent).
    Replace('REPLACE_PREVIEW', [string][int]$ReplacePreview.IsPresent).
    Replace('PREVIEW_LIGHT_ROW', [string]$shiftLightY).Replace('SHIFT_LIGHT_RPM', [string]$ShiftRpm).
    Replace('PREVIEW_MINIMAL_HUD', [string][int]$MinimalHud.IsPresent)
$shell = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace([string][char]13, '').Replace("'", "'\''") + "'")
$options = @(
    '-T', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=hmac-sha1,hmac-md5,hmac-sha2-256,hmac-sha2-512',
    '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc', "root@$HeadUnit"
)
Write-Host "Keep the car parked with the HUD enabled. Enter the head unit password."
Write-Host "The temporary HUD Plus test lasts $Seconds seconds. No plugin files are changed."
if ($MinimalHud) { Write-Host 'Minimal HUD preview: M-colour line above the sample gear 3 and SPORT label.' }
if ($ShiftLight) {
    $shiftPoint = if ($ShiftRpm) { "$ShiftRpm RPM" } else { 'the iDrive Shift point setting' }
    Write-Host "Shift-light preview: $ShiftLight the rev bar, using simulated RPM and $shiftPoint."
}
$ssh = (Get-Command ssh.exe -CommandType Application).Source
$argument = '"' + $shell.Replace('"', '\"') + '"'
$process = Start-Process -FilePath $ssh -ArgumentList ($options + $argument) -NoNewWindow -Wait -PassThru -RedirectStandardInput $worker -RedirectStandardOutput $log -RedirectStandardError $errors
Write-Host "Preview log: $log"
if ($process.ExitCode) { Get-Content -LiteralPath $errors; throw "The parked preview exited with code $($process.ExitCode)." }
