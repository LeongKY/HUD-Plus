[CmdletBinding()]
param(
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9.-]*\z')]
    [string]$HeadUnit = '169.254.199.99',

    [ValidateRange(15, 180)]
    [int]$Seconds = 60,

    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_.-]*\z')]
    [string[]]$Interface = @('lo0','lo1','vlan73','vlan77','vlan86','vlan80','veom0'),

    [ValidateRange(0, 65535)]
    [int]$Port = 0,

    [switch]$IncludeHex
)

$ErrorActionPreference = 'Stop'
$ssh = (Get-Command ssh.exe -CommandType Application).Source
$id = [Guid]::NewGuid().ToString('N').Substring(0, 8)
$local = Join-Path $PSScriptRoot "F15-MOST-send-$id.log"
$remoteScript = @'
umask 077
tcpdump=$(command -v tcpdump) || { echo 'tcpdump is unavailable.'; exit 1; }
usb=
for base in /fs/usb* /mnt/umass* /net/hu-jacinto/fs/usb* /net/hu-jacinto/mnt/umass*; do
    [ -d "$base" ] && [ -w "$base" ] || continue
    [ -n "$usb" ] || usb="$base"
    if [ -f "$base/nbt-aad.log" ]; then usb="$base"; break; fi
done
[ -n "$usb" ] || { echo 'No writable USB mount found.'; exit 2; }
out="$usb/F15-MOST-send-CAPTURE_ID"
mkdir "$out" || exit 2
echo "USB capture: $out"

most_fds=$(pidin -p most fds 2>&1)
echo "$most_fds" > "$out/most-sockets.txt"
echo '=== MOST service sockets ==='
echo "$most_fds"
interfaces=$(ifconfig -l) || exit 1

# Start with the observed loopback service ports. Add the live TCP/UDP endpoints of the MOST service.
filter='(host 127.0.0.1 and (port 56790 or port 4004 or port 4008))'
while read -r fd pid mode offset proto addr peer state rest; do
    case "$proto" in I4TCP|I4UDP) ;; *) continue ;; esac
    for endpoint in "$addr" "$peer"; do
        ip=${endpoint%.*}
        port=${endpoint##*.}
        case "$ip" in 127.0.0.1|160.48.*) ;; *) continue ;; esac
        case "$port" in ''|*[!0-9]*) continue ;; esac
        filter="$filter or (host $ip and port $port)"
    done
done <<EOF
$most_fds
EOF
if [ CAPTURE_PORT -gt 0 ]; then
    filter='(tcp or udp) and port CAPTURE_PORT'
else
    filter="(tcp or udp) and ($filter)"
fi
echo "$filter" > "$out/filter.txt"

pids=
stop_capture() {
    for pid in $pids; do kill -INT "$pid" 2>/dev/null || :; done
    for pid in $pids; do wait "$pid" 2>/dev/null || :; done
    pids=
}
trap 'stop_capture; exit 3' HUP INT TERM
for iface in CAPTURE_INTERFACES; do
    case " $interfaces " in *" $iface "*) ;; *) continue ;; esac
    "$tcpdump" -nn -p -i "$iface" -s 0 -w "$out/$iface.pcap" "$filter" \
        > "$out/$iface.stats.txt" 2>&1 &
    pids="$pids $!"
done
sleep 2
ready=0
for pid in $pids; do if kill -0 "$pid" 2>/dev/null; then ready=1; fi; done
if [ "$ready" -eq 0 ]; then
    for stats in "$out"/*.stats.txt; do cat "$stats"; done
    exit 4
fi
echo 'Capture running. Start or restart factory BMW guidance now. Stay parked.'
sleep CAPTURE_SECONDS
stop_capture

for pcap in "$out"/*.pcap; do
    [ -s "$pcap" ] || continue
    name=${pcap##*/}
    echo "=== $name ==="
    cat "${pcap%.pcap}.stats.txt"
    # Preserve the unmodified pcap on USB. Return a hex copy for analysis if od is available.
    if [ INCLUDE_HEX = 1 ] && command -v od >/dev/null; then
        echo "BEGIN PCAP $name"
        od -A n -t x1 -v "$pcap"
        echo "END PCAP $name"
    fi
done
echo "Capture finished. USB files: $out"
'@.Replace('CAPTURE_ID', $id).Replace('CAPTURE_SECONDS', [string]$Seconds).
    Replace('CAPTURE_INTERFACES', ($Interface -join ' ')).Replace('CAPTURE_PORT', [string]$Port).
    Replace('INCLUDE_HEX', [string][int]$IncludeHex.IsPresent).Replace("`r`n", "`n")

$sshOptions = @(
    '-T', '-p', '22', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=hmac-sha1,hmac-md5,hmac-sha2-256,hmac-sha2-512',
    '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc', "root@$HeadUnit"
)
$shell = 'case $(uname -n) in hu-jacinto*) exec on -f hu-omap /bin/ksh -s;; *) exec /bin/ksh -s;; esac'
$stdinFile = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($stdinFile, $remoteScript + "`n", [Text.UTF8Encoding]::new($false))
    Write-Host "Enter the head unit's SSH password. Local report: $local"
    $process = Start-Process -FilePath $ssh -ArgumentList ($sshOptions + ('"' + $shell + '"')) `
        -NoNewWindow -PassThru -RedirectStandardInput $stdinFile -RedirectStandardOutput $local
    $announced = $false
    do {
        $exited = $process.WaitForExit(500)
        if (!$announced -and (Select-String -LiteralPath $local -SimpleMatch 'Capture running.' -Quiet -ErrorAction SilentlyContinue)) {
            Write-Host 'Capture running. Start or restart factory BMW guidance now. Stay parked.'
            $announced = $true
        }
    } until ($exited)
    Get-Content -LiteralPath $local -TotalCount 2
    if ($process.ExitCode -ne 0) { throw "The parked capture exited with code $($process.ExitCode). See $local." }
} finally {
    Remove-Item -LiteralPath $stdinFile -Force
}
