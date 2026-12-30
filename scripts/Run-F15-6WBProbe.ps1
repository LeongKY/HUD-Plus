[CmdletBinding()]
param([ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9.-]*$')][string]$HeadUnit = '169.254.199.99')

$ErrorActionPreference = 'Stop'
$probe = Join-Path $PSScriptRoot 'hudplus-f15-6wb-probe.so'
$bytes = (Get-Item -LiteralPath $probe).Length
$ssh = (Get-Command ssh.exe -CommandType Application | Select-Object -First 1).Source
$result = Join-Path $PSScriptRoot 'logs'
[void](New-Item -ItemType Directory -Force -Path $result)
$run = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$stdout = Join-Path $result "$run-6wb-6wb.log"
$stderr = Join-Path $result "$run-ssh.log"
$remote = @'
set -eu
umask 077
R=/var/opt/hudplus-f15-6wb-probe.$$
mkdir "$R"
cleanup() { rm -f "$R/probe.so"; rm -R "$R"; }
trap cleanup 0
trap 'exit 130' 1 2 15
cat > "$R/probe.so"
test "$(wc -c < "$R/probe.so")" -eq PROBE_BYTES
socket=
if [ -r /fs/sda0/lib/libsocket.so.3 ]; then socket=:/fs/sda0/lib/libsocket.so.3; fi
export LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib:/fs/sda0/lib
export DSI_IP_ADDRESS=160.48.199.254 DSI_APS_PARTITION_NAME=interaction
LD_PRELOAD="$R/probe.so$socket" /bin/cat </dev/null
'@
$remote = $remote.Replace('PROBE_BYTES', [string]$bytes).Replace([string][char]13, '')
$command = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace("'", "'\''") + "'")
$argsForSsh = @('-T', '-o', 'ConnectTimeout=8', '-o', 'StrictHostKeyChecking=ask',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'MACs=+hmac-sha1', "root@$HeadUnit",
    ('"' + $command.Replace('"', '\"') + '"'))
Write-Host 'Keep the car parked. Turn the factory HUD on and cancel BMW and phone navigation.'
Write-Host "Connecting to $HeadUnit for an ImageGetSize scan of the HUD terminals."
$process = Start-Process -FilePath $ssh -ArgumentList $argsForSsh -NoNewWindow -Wait -PassThru `
    -RedirectStandardInput $probe -RedirectStandardOutput $stdout -RedirectStandardError $stderr
if ((Get-Item -LiteralPath $stdout).Length) { Get-Content -LiteralPath $stdout }
Write-Host "Probe log: $stdout"
if ($process.ExitCode -or !(Select-String -LiteralPath $stdout -Pattern '^Probe complete\.' -Quiet)) {
    Write-Host "SSH and loader log: $stderr"
    if ((Get-Item -LiteralPath $stderr).Length) { Get-Content -LiteralPath $stderr }
    if ($process.ExitCode -eq 255) {
        throw 'SSH failed (exit 255). Check the SSH log before evaluating the probe results. Keep both logs.'
    }
    throw "The probe did not return usable terminal dimensions (exit $($process.ExitCode)). Keep both logs."
}
