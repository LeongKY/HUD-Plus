[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9.:-]+$')][string]$HeadUnit = '169.254.199.99',
    [ValidateSet('F15', 'F30', 'Auto')][string]$Vehicle = 'F15'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Watch-HudPlusSsh.ps1')
$prefix = if ($Vehicle -eq 'Auto') { 'HUD-Plus' } else { "$Vehicle-HUD-Plus" }
$log = Join-Path (Split-Path -Parent $PSScriptRoot) "$prefix-drive-diagnostic-$(Get-Date -Format yyyyMMdd-HHmmss).log"
$remote = @'
P=/var/opt/hmi/data/ID5/Plugins/HUDPlus
if [ ! -f "$P/HUDPlus.manifest" ]; then
    P=/var/opt/hmi/data/ID5/HUDPlusUninstalled
    test -f "$P/HUDPlus.manifest" || { echo 'No HUD Plus installation or uninstall backup found.'; exit 2; }
fi
date -u
echo '=== Worker PID and current vehicle state ==='
for f in /dev/shmem/hudplus.pid /dev/shmem/hudplus-car; do
    if [ -r "$f" ]; then echo "=== $f ==="; cat "$f"; fi
done
echo '=== Drive logs, oldest first ==='
for f in "$P/events.old.log" "$P/events.log"; do
    if [ -r "$f" ]; then echo "=== $f ==="; cat "$f"; fi
done
for f in /dev/shmem/hudplus-plugin.log /dev/shmem/hudplus.log; do
    if [ -r "$f" ]; then echo "=== $f ==="; tail -200 "$f"; fi
done
echo '=== Complete ==='
echo '=== HUD Plus log collection complete ==='
'@
$shell = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace([string][char]13, '').Replace("'", "'\''") + "'")
$options = @(
    '-T', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=hmac-sha1,hmac-md5,hmac-sha2-256,hmac-sha2-512',
    '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc', "root@$HeadUnit"
)
if ($env:HUDPLUS_PASSWORD_PIPE) {
    $options = @('-o', 'PreferredAuthentications=password', '-o', 'NumberOfPasswordPrompts=1') + $options
}
$ssh = (Get-Command ssh.exe -CommandType Application).Source
$argument = '"' + $shell.Replace('"', '\"') + '"'
if ($env:HUDPLUS_PASSWORD_PIPE) {
    Write-Host "Connecting to $HeadUnit over ENET to read the HUD Plus logs."
} else {
    Write-Host 'Enter the head unit password to read the HUD Plus logs.'
}
$process = Start-Process -FilePath $ssh -ArgumentList ($options + $argument) -NoNewWindow -PassThru -RedirectStandardOutput $log
$exitCode = Watch-HudPlusSsh -Process $process -Log $log -CompletionMarker '=== HUD Plus log collection complete ==='
if ($exitCode) { throw "The HUD Plus log read exited with code $exitCode." }
Write-Host "Log saved to $log"
