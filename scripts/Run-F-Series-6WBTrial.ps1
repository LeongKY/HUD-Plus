[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9.-]*$')][string]$HeadUnit = '169.254.199.99',
    [ValidateSet('RevBand','Minimal')][string]$Layout = 'RevBand',
    [ValidateRange(10,45)][int]$Seconds = 25
)

$ErrorActionPreference = 'Stop'
$worker = Join-Path $PSScriptRoot 'hudplus-6wb-trial.so'
$workerSize = (Get-Item -LiteralPath $worker).Length
$ssh = (Get-Command ssh.exe -CommandType Application | Select-Object -First 1).Source
$logs = Join-Path $PSScriptRoot 'logs'
[void](New-Item -ItemType Directory -Force -Path $logs)
$run = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$stdout = Join-Path $logs "$run-6wb-trial.log"
$stderr = Join-Path $logs "$run-ssh.log"
$remote = @'
set -eu
umask 077
P=/var/opt/hmi/data/ID5/Plugins/HUDPlus6WB
stop_trial() {
    cat >/dev/null
    echo "$1"
    exit "$2"
}
if [ ! -d /var/opt/hmi/data/ID5/Plugins ]; then
    stop_trial 'The ID5 Plugins directory is unavailable. Check the head unit and SSH target.' 43
fi
if [ ! -e "$P" ] && [ ! -L "$P" ]; then
    for app in HUDPlus HUDPlusF34 HUDPlusG30 ShiftLight; do
        if [ -e "/var/opt/hmi/data/ID5/Plugins/$app" ]; then
            stop_trial "Existing $app installation detected. Use its own uninstaller before switching to this standalone trial. Nothing changed." 43
        fi
    done
    stop_trial '6WB setup needed. No artwork sent.' 42
fi
if [ -L "$P" ] || ! grep -Fx '6WB-6WB-1' "$P/6wb-trial" >/dev/null 2>&1; then
    stop_trial 'Unrecognized HUDPlus6WB folder. No changes made. Save the logs.' 43
fi
for file in HUDPlus6WB.manifest libHUDPlus6WB.so HUDPlus6WB.xml HUDPlus6WB_ALL_Images.zip; do
    test -s "$P/$file" || stop_trial "Incomplete 6WB installation. Missing $file. Check Status before proceeding." 43
done
test ! -e "$P/disabled" || stop_trial 'The iDrive boot guard disabled this plugin. Save the Status log. Do not run the trial.' 43
test -s /dev/shmem/hudplus-6wb-car || stop_trial '6WB installed, waiting for car data. Restart iDrive, wait for it to finish loading, then select S for Status.' 43
test ! -e "$P/on" || { echo 'Turn HUD+ Enable off in iDrive before running the trial.'; exit 2; }
if [ -r /dev/shmem/hudplus.pid ]; then
    pid=$(cat /dev/shmem/hudplus.pid)
    case "$pid" in
        ''|0|*[!0-9]*) echo 'The installed worker PID file is invalid.'; exit 2 ;;
    esac
    if kill -0 "$pid" 2>/dev/null; then echo 'Wait for the installed HUD Plus worker to exit.'; exit 2; fi
fi
L=/dev/shmem/hudplus-6wb-parked-trial
test ! -e /var/opt/hmi/data/ID5/.hud-plus-install-lock || exit 2
mkdir "$L" || { echo 'A trial lock is already present. Wait for the other run or reboot iDrive while parked.'; exit 2; }
R=/var/opt/hudplus-6wb-parked-trial.$$
created=0
cleanup() {
    if [ "$created" -eq 1 ]; then
        rm -f "$R/worker.so"
        rm -R "$R"
    fi
    rm -R "$L"
}
trap cleanup 0
trap 'exit 130' 1 2 15
mkdir "$R"
created=1
cat > "$R/worker.so"
test "$(wc -c < "$R/worker.so")" -eq TRIAL_BYTES
socket=
if [ -r /fs/sda0/lib/libsocket.so.3 ]; then socket=:/fs/sda0/lib/libsocket.so.3; fi
export LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib:/fs/sda0/lib
export DSI_IP_ADDRESS=160.48.199.254 DSI_APS_PARTITION_NAME=interaction
SL_MODE=6wb-layout-trial HUDPLUS_6WB_MINIMAL=TRIAL_MINIMAL HUDPLUS_6WB_SECONDS=TRIAL_SECONDS \
    LD_PRELOAD="$R/worker.so$socket" /bin/cat </dev/null
'@
$remote = $remote.Replace('TRIAL_BYTES', [string]$workerSize).
    Replace('TRIAL_MINIMAL', [string][int]($Layout -eq 'Minimal')).
    Replace('TRIAL_SECONDS', [string]$Seconds).Replace([string][char]13, '')
$command = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace("'", "'\''") + "'")
$argsForSsh = @('-T', '-o', 'ConnectTimeout=8', '-o', 'StrictHostKeyChecking=ask',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'MACs=+hmac-sha1', "root@$HeadUnit",
    ('"' + $command.Replace('"', '\"') + '"'))
Write-Host "Park with the factory HUD on, disconnect the phone and cancel navigation. The trial runs for up to $Seconds seconds."
$process = Start-Process -FilePath $ssh -ArgumentList $argsForSsh -NoNewWindow -Wait -PassThru `
    -RedirectStandardInput $worker -RedirectStandardOutput $stdout -RedirectStandardError $stderr
if ((Get-Item -LiteralPath $stdout).Length) { Get-Content -LiteralPath $stdout }
Write-Host "Trial log: $stdout"
if ($process.ExitCode -eq 42 -and (Select-String -LiteralPath $stdout -Pattern '^6WB setup needed\.' -Quiet)) {
    Write-Host 'The included 6WB plugin supplies Park, speed and navigation data. No separate F30 download is needed.'
    Write-Host 'It stays installed until you select U in HUD-Plus-6WB.cmd.'
    if ((Read-Host 'Install the bundled 6WB plugin now? Type Y to install or press Enter to cancel') -ne 'Y') {
        Write-Host 'Cancelled. No plugin installed and no artwork sent.'
        exit 0
    }
    & (Join-Path $PSScriptRoot '6WB.ps1') -Action Install -HeadUnit $HeadUnit
    Write-Host 'Restart iDrive while parked, then open HUD-Plus-6WB.cmd and select S before R or T.'
    exit 0
}
if ($process.ExitCode -eq 43) {
    Write-Host "Trial stopped before drawing. See the message above and $stderr"
    exit 1
}
if ($process.ExitCode -or !(Select-String -LiteralPath $stdout -Pattern '^6WB auto layout:' -Quiet)) {
    if ((Get-Item -LiteralPath $stderr).Length) { Get-Content -LiteralPath $stderr }
    Write-Host "SSH log: $stderr"
    if ($process.ExitCode -eq 255) {
        throw 'SSH failed (exit 255). Check the SSH log before evaluating the HUD layout. Keep both logs.'
    }
    throw "The layout trial did not confirm a bitmap (exit $($process.ExitCode)). Keep both logs."
}
