[CmdletBinding()]
param(
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9.-]*\z')]
    [string]$HeadUnit = '169.254.199.99',

    [ValidateRange(15, 3600)]
    [int]$Seconds = 2700,

    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_.-]*\z')]
    [string]$Interface = 'veom0',

    [ValidateRange(1, 65535)]
    [int]$Port = 5555,

    [ValidatePattern('\A(?:[0-9]{1,3}\.){3}[0-9]{1,3}\z')]
    [string]$EndpointA = '160.48.199.253',

    [ValidatePattern('\A(?:[0-9]{1,3}\.){3}[0-9]{1,3}\z')]
    [string]$EndpointB = '160.48.199.254',

    [ValidatePattern('\A[0-9a-f]{8}\z')]
    [string]$Status,

    [ValidatePattern('\A[0-9a-f]{8}\z')]
    [string]$Stop
)

$ErrorActionPreference = 'Stop'
$ssh = (Get-Command ssh.exe -CommandType Application).Source
if ($Status -and $Stop) { throw 'Use either -Status or -Stop.' }
foreach ($endpoint in $EndpointA, $EndpointB) {
    if (($endpoint.Split('.') | Where-Object { [int]$_ -gt 255 }).Count) {
        throw "Invalid IPv4 endpoint: $endpoint"
    }
}
if ($EndpointA -eq $EndpointB) { throw 'Provide two distinct MOST endpoints.' }
$id = if ($Status) { $Status } elseif ($Stop) { $Stop } else { [Guid]::NewGuid().ToString('N').Substring(0, 8) }
$mode = if ($Status) { 'status' } elseif ($Stop) { 'stop' } else { 'start' }
$localReport = Join-Path $PSScriptRoot "F15-MOST-drive-$id-$mode.log"
$remoteScript = @'
exec 2>&1
umask 077
usb=
for base in /fs/usb* /mnt/umass* /net/hu-jacinto/fs/usb* /net/hu-jacinto/mnt/umass*; do
    [ -d "$base" ] || continue
    if [ 'CAPTURE_MODE' != start ]; then
        [ -d "$base/F15-MOST-drive-CAPTURE_ID" ] || continue
        usb="$base"
        break
    fi
    [ -w "$base" ] || continue
    [ -n "$usb" ] || usb="$base"
    if [ -f "$base/nbt-aad.log" ]; then usb="$base"; break; fi
done
[ -n "$usb" ] || { echo 'USB stick or capture folder was not found.'; exit 2; }
out="$usb/F15-MOST-drive-CAPTURE_ID"
echo "USB capture: $out"
worker='/dev/shmem/f15-most-drive-CAPTURE_ID.sh'
if [ 'CAPTURE_MODE' = stop ]; then
    processes=$(pidin -p tcpdump ar) || exit 4
    matches=
    while read -r candidate args; do
        case "$candidate" in ''|*[!0-9]*) continue ;; esac
        case " $args " in *" -w $out/most.pcap "*) matches="$matches $candidate" ;; esac
    done <<EOF
$processes
EOF
    set -- $matches
    case "$#" in
        0) echo 'No active tcpdump process matched this capture.' ;;
        1)
            kill -INT "$1" 2>/dev/null || :
            attempt=0
            while ! grep -q 'packets captured' "$out/tcpdump.txt" && [ "$attempt" -lt 15 ]; do
                sleep 1
                attempt=$((attempt + 1))
            done
            ;;
        *) echo 'Multiple tcpdump processes matched the same capture ID. No signal sent.'; exit 4 ;;
    esac
    if [ -s "$out/most.pcap" ] && grep -q 'packets captured' "$out/tcpdump.txt"; then
        if [ "$#" -eq 1 ]; then
            echo 'COMPLETE: stopped early and closed the USB file.' > "$out/stopped-early.txt"
            cat "$out/stopped-early.txt"
        else
            cat "$out/status.txt"
        fi
        cat "$out/tcpdump.txt"
        exit 0
    fi
    echo 'Could not verify that tcpdump closed the capture cleanly. Check tcpdump.txt.'
    exit 5
fi
if [ 'CAPTURE_MODE' = status ]; then
    for name in stopped-early.txt status.txt tcpdump.txt worker.txt; do
        [ -s "$out/$name" ] || continue
        echo "=== $name ==="
        cat "$out/$name"
    done
    ls -l "$out"
    if [ ! -s "$out/status.txt" ]; then
        echo 'No recorder status was written.'
        exit 4
    fi
    exit 0
fi

tcpdump=$(command -v tcpdump) || { echo 'tcpdump is unavailable.'; exit 3; }
launcher=$(command -v on) || { echo 'QNX on is unavailable.'; exit 3; }
mkdir "$out" || exit 2
cat > "$worker" <<'WORKER'
umask 077
out=$1
tcpdump=$2
seconds=$3
iface=$4
filter=$5
rm -f "$0"

# Capture the selected MOST TCP link in both directions.
echo "$filter" > "$out/filter.txt"
echo "$iface" > "$out/interface.txt"
pid=
stop_capture() {
    if [ -n "$pid" ]; then kill -INT "$pid" 2>/dev/null || :; fi
}
trap '' HUP
trap 'stop_capture' INT TERM

"$tcpdump" -nn -p -i "$iface" -s 0 -U -w "$out/most.pcap" "$filter" > "$out/tcpdump.txt" 2>&1 &
pid=$!
sleep 1
if ! kill -0 "$pid" 2>/dev/null; then
    wait "$pid" 2>/dev/null || :
    if grep -qi -e 'invalid option.*U' -e 'unknown option.*U' -e 'illegal option.*U' -e 'packet buffering.*not supported' "$out/tcpdump.txt"; then
        echo 'Packet-by-packet flushing unavailable. Clean shutdown will close the file.' > "$out/flush.txt"
        "$tcpdump" -nn -p -i "$iface" -s 0 -w "$out/most.pcap" "$filter" > "$out/tcpdump.txt" 2>&1 &
        pid=$!
        sleep 1
    fi
fi
if ! kill -0 "$pid" 2>/dev/null || ! grep -F "listening on $iface" "$out/tcpdump.txt" >/dev/null; then
    stop_capture
    wait "$pid" 2>/dev/null || :
    echo "FAILED: tcpdump did not open $iface." > "$out/status.txt"
    exit 4
fi

echo "RECORDING: up to $seconds seconds" > "$out/status.txt"
date -u > "$out/started-utc.txt"
# Poll the recorder so a separate Stop request ends this worker promptly.
elapsed=0
while [ "$elapsed" -lt "$seconds" ] && kill -0 "$pid" 2>/dev/null; do
    sleep 1
    elapsed=$((elapsed + 1))
done
if [ "$elapsed" -ge "$seconds" ]; then stop_capture; fi
if wait "$pid" && [ -s "$out/most.pcap" ] && grep -q 'packets captured' "$out/tcpdump.txt"; then
    echo 'COMPLETE: tcpdump closed the USB file.' > "$out/status.txt"
else
    echo 'FAILED: tcpdump exited with an error. See tcpdump.txt.' > "$out/status.txt"
fi
date -u > "$out/ended-utc.txt"
WORKER
if ! "$launcher" -d -s /bin/ksh "$worker" "$out" "$tcpdump" CAPTURE_SECONDS 'CAPTURE_INTERFACE' \
        'tcp and port CAPTURE_PORT and host CAPTURE_A and host CAPTURE_B' \
        </dev/null > "$out/worker.txt" 2>&1; then
    rm -f "$worker"
    cat "$out/worker.txt"
    exit 4
fi

attempt=0
while [ "$attempt" -lt 10 ]; do
    if [ -s "$out/status.txt" ]; then
        cat "$out/status.txt"
        if grep -q '^RECORDING:' "$out/status.txt"; then
            echo 'The recorder is detached. You can unplug ENET after this window returns.'
            exit 0
        fi
        cat "$out/tcpdump.txt"
        exit 4
    fi
    sleep 1
    attempt=$((attempt + 1))
done
echo 'The detached recorder did not report ready. Check the capture status before driving.'
cat "$out/worker.txt"
exit 4
'@.Replace('CAPTURE_MODE', $mode).Replace('CAPTURE_ID', $id).Replace('CAPTURE_SECONDS', [string]$Seconds).
    Replace('CAPTURE_INTERFACE', $Interface).Replace('CAPTURE_PORT', [string]$Port).
    Replace('CAPTURE_A', $EndpointA).Replace('CAPTURE_B', $EndpointB).Replace("`r`n", "`n")

$options = @(
    '-T', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=hmac-sha1,hmac-md5,hmac-sha2-256,hmac-sha2-512',
    '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc', "root@$HeadUnit"
)
$shell = 'case $(uname -n) in hu-jacinto*) exec on -f hu-omap /bin/ksh -s;; *) exec /bin/ksh -s;; esac'
$stdinFile = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($stdinFile, $remoteScript + "`n", [Text.UTF8Encoding]::new($false))
    Write-Host "Enter the head unit's SSH password. Capture ID $id."
    $process = Start-Process -FilePath $ssh -ArgumentList ($options + ('"' + $shell + '"')) `
        -NoNewWindow -Wait -PassThru -RedirectStandardInput $stdinFile -RedirectStandardOutput $localReport
    Get-Content -LiteralPath $localReport
    if ($process.ExitCode -ne 0) { throw "F15 capture $mode exited with code $($process.ExitCode). See $localReport." }
} finally {
    Remove-Item -LiteralPath $stdinFile -Force
}
