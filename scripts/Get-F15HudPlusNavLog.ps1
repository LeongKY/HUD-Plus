[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9.:-]+$')][string]$HeadUnit = '169.254.199.99',
    [ValidateRange(0, 120)][int]$WatchSeconds = 0
)

$ErrorActionPreference = 'Stop'
$log = Join-Path (Split-Path -Parent $PSScriptRoot) 'F15-HUD-Plus-navigation.log'
$remote = @'
snapshot() {
echo '=== Android Auto state ==='
cat /dev/shmem/nbt-aad-state 2>/dev/null || :
ls -l /var/opt/aa/kombi-nav /var/opt/aa/kombi-nav-anydist /dev/shmem/nbt-aad-kombi-nav.shown 2>/dev/null || :
echo '=== Current Android Auto navigation events ==='
for f in /dev/shmem/nbt-aad.log /mnt/umass*/nbt-aad.log; do
    if [ -f "$f" ]; then
        echo "=== $f ==="
        grep -E 'Build:|nav status ch10|\[HudTerm\] (ready ->|factory-nav ->|offline ->)|\[KombiNav\] (SHOW|CLEAR|YIELD|HUD|cluster arrows|.*failed|.*refused)' "$f" |
            tail -45 | sed "s/ | road .*$//"
    fi
done
echo '=== Factory guidance ==='
grep '^nav ' /dev/shmem/hudplus-car 2>/dev/null || :
echo '=== End ==='
}
snapshot
if [ WATCH_SECONDS -gt 0 ]; then
    sleep WATCH_SECONDS
    snapshot
fi
'@
$remote = $remote.Replace('WATCH_SECONDS', [string]$WatchSeconds)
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
Write-Host 'Enter the head unit password to read the navigation log.'
$process = Start-Process -FilePath $ssh -ArgumentList ($options + $argument) -NoNewWindow -Wait -PassThru -RedirectStandardOutput $log
Get-Content -LiteralPath $log
if ($process.ExitCode) { throw "The navigation log read exited with code $($process.ExitCode)." }
