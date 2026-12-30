[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9.-]*$')][string]$HeadUnit = '169.254.199.99',
    [ValidateSet('RevBand','Minimal')][string]$Layout = 'RevBand',
    [ValidateRange(10,45)][int]$Seconds = 25
)

$ErrorActionPreference = 'Stop'
$worker = Join-Path $PSScriptRoot 'hudplus-6wb-trial.so'
$workerSize = (Get-Item -LiteralPath $worker).Length
$ssh = (Get-Command ssh.exe -CommandType Application).Source
$logs = Join-Path $PSScriptRoot 'logs'
[void](New-Item -ItemType Directory -Force -Path $logs)
$run = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$stdout = Join-Path $logs "$run-6wb-trial.log"
$stderr = Join-Path $logs "$run-ssh.log"
$remote = @'
set -eu
umask 077
P=/var/opt/hmi/data/ID5/Plugins/HUDPlus6WB
test -r "$P/HUDPlus6WB.manifest" || { echo 'Install the 6WB plugin and reboot iDrive first.'; exit 2; }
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
if ($process.ExitCode -or !(Select-String -LiteralPath $stdout -Pattern '^6WB auto layout:' -Quiet)) {
    if ((Get-Item -LiteralPath $stderr).Length) { Get-Content -LiteralPath $stderr }
    Write-Host "SSH log: $stderr"
    if ($process.ExitCode -eq 255) {
        throw 'SSH failed (exit 255). Check the SSH log before evaluating the HUD layout. Keep both logs.'
    }
    throw "The layout trial did not confirm a bitmap (exit $($process.ExitCode)). Keep both logs."
}
