[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9.:-]+$')][string]$HeadUnit = '169.254.199.99',
    [ValidateSet('Install', 'Update', 'Uninstall', 'Verify', 'Restore', 'RestoreUpdate', 'TestWorker', 'RestoreWorker')][string]$Action = 'Install',
    [switch]$AASessionPriority,
    [switch]$Restart
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$worker = Join-Path $repoRoot 'out/f15-hud-plus/hudplus-worker.so'
$plugin = Join-Path $repoRoot 'out/f15-hud-plus/libHUDPlus.so'
$log = Join-Path $repoRoot "F15-HUD-Plus-$($Action.ToLowerInvariant()).log"
$payload = $null
$workerSize = 0
$pluginSize = 0
$imageDbSize = 0
if ($Action -in 'Install','Update','TestWorker') {
    $workerSize = (Get-Item -LiteralPath $worker).Length
    if ($Action -eq 'TestWorker') {
        $payload = $worker
    } else {
        $workerBytes = [IO.File]::ReadAllBytes($worker)
        $pluginBytes = [IO.File]::ReadAllBytes($plugin)
        $pluginSize = $pluginBytes.Length
        Add-Type -AssemblyName System.IO.Compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $images = [IO.MemoryStream]::new()
        try {
            $archive = [IO.Compression.ZipArchive]::new($images, [IO.Compression.ZipArchiveMode]::Create, $true)
            try {
                foreach ($name in '55001.png','55002.png') {
                    $file = Join-Path $repoRoot "plugin/images/$name"
                    $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file, $name)
                }
            } finally { $archive.Dispose() }
            $imageDb = $images.ToArray()
        } finally { $images.Dispose() }
        $imageDbSize = $imageDb.Length
        $payload = Join-Path $repoRoot ('hud-plus-upload-' + [Guid]::NewGuid().ToString('N') + '.bin')
        [IO.File]::WriteAllBytes($payload, [byte[]]($pluginBytes + $workerBytes + $imageDb))
    }
}

$remote = @'
set -eu
umask 077
D=/var/opt/hmi/data/ID5
P=$D/Plugins/HUDPlus
B=$D/HUDPlusUninstalled
U=$D/HUDPlusBeforeUpdate
V=$D/HUDPlusWorkerBackup.so
W=$D/.hud-plus-work.$$
L=$D/.hud-plus-install-lock
operation=HUDPLUS_OPERATION

current=
if [ -f "$P/HUDPlus.manifest" ]; then
    current=$P
elif [ -e "$P" ]; then
    echo 'The HUD Plus directory is missing its manifest.'
    exit 2
fi

select_connector() {
    requested=$1
    used=' '
    for manifest in "$D"/Plugins/*/*.manifest "$D"/PluginsCoded/*/*.manifest \
        /opt/hmi/ID5/data/ro/Plugins/*/*.manifest /opt/hmi/ID5/data/ro/PluginsCoded/*/*.manifest; do
        [ -f "$manifest" ] || continue
        [ "$manifest" != "$P/HUDPlus.manifest" ] || continue
        for menu in "${manifest%/*}"/*.xml; do
            [ -f "$menu" ] || continue
            if grep -E '<pluginApp[[:space:]][^>]*[[:space:]]text="HUD Plus"' "$menu" >/dev/null; then
                echo "Another HUD Plus menu is installed: $menu"
                echo 'Remove it before installing or restoring HUD Plus.'
                exit 2
            fi
        done
        ids=$(sed -n 's/.*<id>[[:space:]]*\([0-9][0-9]*\)[[:space:]]*<\/id>.*/\1/p' "$manifest") || exit 2
        for id in $ids; do used="$used$id "; done
    done
    if [ -n "$requested" ]; then
        case "$requested" in
            *[!0-9]*) echo 'The saved HUD Plus connector is invalid.'; exit 2 ;;
        esac
        case "$used" in *" $requested "*)
            echo "Another app uses saved HUD Plus connector $requested."
            exit 2
            ;;
        esac
        connector=$requested
    else
        connector=
        for candidate in 230 231 232 233 234 235 236 237 238 239; do
            case "$used" in *" $candidate "*) continue ;; esac
            connector=$candidate
            break
        done
        if [ -z "$connector" ]; then
            echo 'No unused HUD Plus connector from 230 through 239.'
            exit 2
        fi
    fi
    echo "Using HUD Plus connector $connector."
}

saved_connector() {
    sed -n 's/.*<id>[[:space:]]*\([0-9][0-9]*\)[[:space:]]*<\/id>.*/\1/p' "$1"
}

restart_idrive() {
    if [ 'RESTART_IDRIVE' = 1 ] && [ -x /opt/car/bin/OnOffDSICommander ]; then
        echo 'Restarting iDrive to load the menu.'
        if LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib \
            DSI_IP_ADDRESS=160.48.199.254 DSI_APS_PARTITION_NAME=interaction \
            /opt/car/bin/OnOffDSICommander appreset; then
            return
        fi
        echo 'Automatic restart failed. Hold the iDrive volume knob until the screen goes dark.'
    else
        echo 'Restart iDrive to load the menu.'
    fi
}

if [ "$operation" = Verify ]; then
    test -n "$current" || { echo 'No HUD plugin is installed.'; exit 2; }
    ls -l "$current"
    if [ -f /dev/shmem/hudplus.log ]; then tail -30 /dev/shmem/hudplus.log; fi
    if [ 'RESTART_IDRIVE' = 1 ]; then restart_idrive; fi
    exit 0
fi

if [ -n "$current" ] && [ -f "$current/on" ]; then
    echo 'Untick the existing HUD switch first.'
    exit 2
fi
test ! -f /dev/shmem/hudplus.pid ||
    { echo 'A HUD worker is running. Wait for it to stop.'; exit 2; }
mkdir "$L" || { echo 'A HUD install or restore is already in progress.'; exit 2; }
backup=
finish() {
    if [ -n "$backup" ] && [ -d "$backup" ] && [ ! -d "$P" ]; then
        mv "$backup" "$P"
    fi
    rm -rf "$W" "$L"
}
trap finish 0
trap 'exit 130' 1 2 15
mkdir "$W"

case "$operation" in
Install|Update)
    if [ "$operation" = Update ]; then
        test -n "$current" || { echo 'No existing HUD Plus installation.'; exit 2; }
        existing=$(saved_connector "$P/HUDPlus.manifest")
        test -n "$existing" || { echo 'The existing HUD Plus connector is missing.'; exit 2; }
        select_connector "$existing"
    else
        test -z "$current" || { echo 'HUD Plus is already installed. Use Update.'; exit 2; }
        select_connector ''
    fi
    /bin/cat > "$W/payload"
    test "$(wc -c < "$W/payload")" -eq PAYLOAD_SIZE
    mkdir "$W/stage"
    if [ -n "$current" ]; then cp -pR "$current/." "$W/stage/"; fi
    # The copied libraries can still be mapped by iDrive. Replace only the staged copies.
    rm -f "$W/stage/libHUDPlus.so" "$W/stage/hudplus-worker.so" "$W/stage/HUDPlus_ALL_Images.zip"
    dd if="$W/payload" of="$W/stage/libHUDPlus.so" bs=1 count=PLUGIN_SIZE 2>/dev/null
    dd if="$W/payload" of="$W/stage/hudplus-worker.so" bs=1 skip=PLUGIN_SIZE count=WORKER_SIZE 2>/dev/null
    dd if="$W/payload" of="$W/stage/HUDPlus_ALL_Images.zip" bs=1 skip=IMAGE_DB_OFFSET 2>/dev/null
    test "$(wc -c < "$W/stage/libHUDPlus.so")" -eq PLUGIN_SIZE
    test "$(wc -c < "$W/stage/hudplus-worker.so")" -eq WORKER_SIZE
    test "$(wc -c < "$W/stage/HUDPlus_ALL_Images.zip")" -eq IMAGE_DB_SIZE
    /bin/cat > "$W/stage/HUDPlus.manifest" <<'HUDPLUS_MANIFEST'
MANIFEST_XML
HUDPLUS_MANIFEST
    /bin/cat > "$W/stage/HUDPlus.xml" <<'HUDPLUS_MENU'
MENU_XML
HUDPLUS_MENU
    sed "s/<id>230<\/id>/<id>$connector<\/id>/" "$W/stage/HUDPlus.manifest" > "$W/assigned.manifest"
    grep -F "<id>$connector</id>" "$W/assigned.manifest" >/dev/null
    mv "$W/assigned.manifest" "$W/stage/HUDPlus.manifest"
    grep '<name>HUDPlus</name>' "$W/stage/HUDPlus.manifest" >/dev/null
    grep 'id="158" text="V1.0.6"' "$W/stage/HUDPlus.xml" >/dev/null
    chmod 755 "$W/stage" "$W/stage/libHUDPlus.so" "$W/stage/hudplus-worker.so"
    chmod 644 "$W/stage/HUDPlus.manifest" "$W/stage/HUDPlus.xml" "$W/stage/HUDPlus_ALL_Images.zip"
    if [ 'AA_SESSION_PRIORITY' = 1 ]; then : > "$W/stage/aa-session-priority"; fi
    if [ -n "$current" ]; then
        if [ -e "$U" ]; then
            saved="$U.previous.$$"
            test ! -e "$saved"
            mv "$U" "$saved"
            echo "Older update backup retained at $saved."
        fi
        backup=$U
        mv "$current" "$U"
    fi
    mv "$W/stage" "$P"
    backup=
    echo "HUD Plus V1.0.6 installed at $P."
    if [ -n "$current" ]; then echo "Previous app saved at $U."; fi
    ;;
Uninstall)
    test -n "$current" || { echo 'HUD Plus is already uninstalled.'; exit 0; }
    if [ -e "$B" ]; then
        saved="$B.previous.$$"
        test ! -e "$saved"
        mv "$B" "$saved"
        echo "Older uninstall backup retained at $saved."
    fi
    mv "$P" "$B"
    echo "HUD Plus uninstalled. Settings and logs saved at $B."
    ;;
Restore|RestoreUpdate)
    if [ "$operation" = RestoreUpdate ]; then source=$U; else source=$B; fi
    test -f "$source/HUDPlus.manifest" || { echo "No HUD Plus backup at $source."; exit 2; }
    previous=$(saved_connector "$source/HUDPlus.manifest")
    test -n "$previous" || { echo 'The backup HUD Plus connector is missing.'; exit 2; }
    select_connector "$previous"
    if [ -n "$current" ]; then
        saved="$D/HUDPlusBeforeRestore.$$"
        test ! -e "$saved"
        backup=$saved
        mv "$current" "$saved"
    fi
    mv "$source" "$P"
    backup=
    echo "HUD Plus restored at $P."
    ;;
TestWorker|RestoreWorker)
    test -n "$current" || { echo 'Install HUD Plus before swapping its worker.'; exit 2; }
    if [ "$operation" = TestWorker ]; then
        /bin/cat > "$W/worker.so"
        test "$(wc -c < "$W/worker.so")" -eq WORKER_SIZE
        if [ ! -f "$V" ]; then
            cp -p "$P/hudplus-worker.so" "$W/previous-worker.so"
            mv "$W/previous-worker.so" "$V"
        fi
        chmod 755 "$W/worker.so"
    else
        test -f "$V" || { echo 'No prior HUD Plus worker backup.'; exit 2; }
        cp -p "$V" "$W/worker.so"
    fi
    mv -f "$W/worker.so" "$P/hudplus-worker.so"
    echo 'HUD Plus worker updated. Turn HUD+ Enable back on.'
    exit 0
    ;;
esac
finish
trap - 0
restart_idrive
'@
$manifest = [IO.File]::ReadAllText((Join-Path $repoRoot 'plugin/HUDPlus.manifest')).TrimEnd()
$menu = [IO.File]::ReadAllText((Join-Path $repoRoot 'plugin/HUDPlus.xml')).TrimEnd()
$remote = $remote.Replace('HUDPLUS_OPERATION', $Action).
    Replace('AA_SESSION_PRIORITY', [string][int]$AASessionPriority.IsPresent).
    Replace('RESTART_IDRIVE', [string][int]$Restart.IsPresent).
    Replace('PAYLOAD_SIZE', [string]($pluginSize + $workerSize + $imageDbSize)).
    Replace('PLUGIN_SIZE', [string]$pluginSize).
    Replace('WORKER_SIZE', [string]$workerSize).
    Replace('IMAGE_DB_OFFSET', [string]($pluginSize + $workerSize)).
    Replace('IMAGE_DB_SIZE', [string]$imageDbSize).
    Replace('MANIFEST_XML', $manifest).
    Replace('MENU_XML', $menu)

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
$parameters = @{
    FilePath = $ssh; ArgumentList = ($options + $argument); NoNewWindow = $true
    Wait = $true; PassThru = $true; RedirectStandardOutput = $log
}
if ($payload) { $parameters.RedirectStandardInput = $payload }
Write-Host "F15 HUD Plus $Action. Keep the car parked and enter the head unit password."
try {
    $process = Start-Process @parameters
    Get-Content -LiteralPath $log
    if ($process.ExitCode) { throw "F15 HUD Plus $Action exited with code $($process.ExitCode)." }
} finally {
    if ($payload -and $Action -in 'Install','Update') { Remove-Item -LiteralPath $payload }
}
