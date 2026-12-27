[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9.:-]+$')][string]$HeadUnit = '169.254.199.99',
    [ValidateSet('Install', 'Update', 'Uninstall', 'Verify', 'Restore', 'RestoreUpdate', 'TestWorker', 'RestoreWorker', 'ReplaceShiftLight', 'RestoreShiftLight')][string]$Action = 'Install',
    [ValidateSet('F15', 'F30')][string]$Vehicle = 'F15',
    [string]$TestWorkerPath,
    [switch]$AASessionPriority,
    [switch]$Restart,
    [switch]$AutoProfile
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Watch-HudPlusSsh.ps1')
$ssh = Find-HudPlusSsh
$repoRoot = Split-Path -Parent $PSScriptRoot
$menu = [IO.File]::ReadAllText((Join-Path $repoRoot 'plugin/HUDPlus.xml')).TrimEnd()
$version = ([xml]$menu).SelectSingleNode('//label[@id="158"]')
if (!$version -or $version.text -cnotmatch '^V[0-9]+\.[0-9]+\.[0-9]+$') { throw 'The HUD Plus menu version is missing or invalid.' }
$requestedProfile = $Vehicle
if ($Action -in 'ReplaceShiftLight','RestoreShiftLight') {
    if ($PSBoundParameters.ContainsKey('Vehicle') -and $Vehicle -ne 'F30') {
        throw 'ShiftLight replacement and restore are provided for the F30.'
    }
    $requestedProfile = 'F30'
} elseif ($AutoProfile -and !$PSBoundParameters.ContainsKey('Vehicle')) {
    $requestedProfile = 'Auto'
}
if ($TestWorkerPath -and $Action -ne 'TestWorker') { throw '-TestWorkerPath requires -Action TestWorker.' }
$logPrefix = if ($requestedProfile -eq 'Auto') { 'HUD-Plus' } else { "$requestedProfile-HUD-Plus" }
$log = Join-Path $repoRoot "$logPrefix-$($Action.ToLowerInvariant()).log"
$payload = $null
$workerSize = 0
$payloadSize = 0
$imageDbOffset = 0
$imageDbSize = 0
$profileCases = @()
if ($Action -eq 'TestWorker') {
    if ($TestWorkerPath) {
        $payload = (Resolve-Path -LiteralPath $TestWorkerPath).Path
    } else {
        if ($requestedProfile -eq 'Auto') { throw 'Use -Vehicle F15 or -Vehicle F30 for TestWorker, or provide -TestWorkerPath.' }
        $payload = Join-Path $repoRoot "out/$($requestedProfile.ToLowerInvariant())-hud-plus/hudplus-worker.so"
    }
    $workerSize = (Get-Item -LiteralPath $payload).Length
} elseif ($Action -in 'Install','Update','ReplaceShiftLight') {
    $profiles = if ($requestedProfile -eq 'Auto') { 'F15', 'F30' } else { $requestedProfile }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $package = [IO.MemoryStream]::new()
    try {
        foreach ($profile in $profiles) {
            $buildDir = Join-Path $repoRoot "out/$($profile.ToLowerInvariant())-hud-plus"
            $pluginOffset = $package.Position
            $pluginBytes = [IO.File]::ReadAllBytes((Join-Path $buildDir 'libHUDPlus.so'))
            $package.Write($pluginBytes, 0, $pluginBytes.Length)
            $workerOffset = $package.Position
            $workerBytes = [IO.File]::ReadAllBytes((Join-Path $buildDir 'hudplus-worker.so'))
            $package.Write($workerBytes, 0, $workerBytes.Length)
            $profileCases += "        $profile) plugin_offset=$pluginOffset; plugin_size=$($pluginBytes.Length); worker_offset=$workerOffset; worker_size=$($workerBytes.Length) ;;"
        }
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
        $imageDbOffset = $package.Position
        $imageDbSize = $imageDb.Length
        $package.Write($imageDb, 0, $imageDbSize)
        $payloadSize = $package.Length
        $payload = Join-Path $repoRoot ('hud-plus-upload-' + [Guid]::NewGuid().ToString('N') + '.bin')
        [IO.File]::WriteAllBytes($payload, $package.ToArray())
    } finally { $package.Dispose() }
}

$remote = @'
set -eu
umask 077
D=/var/opt/hmi/data/ID5
P=$D/Plugins/HUDPlus
S=$D/Plugins/ShiftLight
SB=$D/ShiftLightBeforeHUDPlus
B=$D/HUDPlusUninstalled
U=$D/HUDPlusBeforeUpdate
V=$D/HUDPlusWorkerBackup.so
W=$D/.hud-plus-work.$$
L=$D/.hud-plus-install-lock
operation=HUDPLUS_OPERATION
requested_profile=HUDPLUS_REQUESTED_PROFILE

case "$operation" in
    Install|Update|ReplaceShiftLight|Restore|RestoreUpdate|RestoreShiftLight)
        if [ -f "$D/Plugins/HUDPlusG30/HUDPlusG30.manifest" ]; then
            echo 'A G30 HUD Plus profile is installed. Select G30 in the installer for G30 operations.' >&2
            exit 2
        fi
        ;;
esac

find_current() {
    current=
    if [ -f "$P/HUDPlus.manifest" ]; then
        current=$P
    elif [ -e "$P" ]; then
        echo 'The HUD Plus directory is missing its manifest.'
        exit 2
    fi
}

select_connector() {
    requested=$1
    used=' '
    for manifest in "$D"/Plugins/*/*.manifest "$D"/PluginsCoded/*/*.manifest \
        /opt/hmi/ID5/data/ro/Plugins/*/*.manifest /opt/hmi/ID5/data/ro/PluginsCoded/*/*.manifest; do
        [ -f "$manifest" ] || continue
        [ "$manifest" != "$P/HUDPlus.manifest" ] || continue
        if [ "$operation" = ReplaceShiftLight ] && [ "$manifest" = "$S/ShiftLight.manifest" ]; then
            continue
        fi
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

installed_profile() {
    if [ -f "$current/worker-profile" ]; then
        saved_profile=$(cat "$current/worker-profile")
        case "$saved_profile" in F15|F30) echo "$saved_profile"; return ;; esac
    fi
    # Legacy builds identify themselves in their embedded startup message.
    if [ -r "$current/hudplus-worker.so" ]; then
        LC_ALL=C tr -cs '[:print:]' '\n' < "$current/hudplus-worker.so" |
            sed -n -e 's/.*HUD Plus v[0-9.]* F15 service started.*/F15/p' \
                   -e 's/.*HUD Plus v[0-9.]* F30 service started.*/F30/p' | sort -u
    fi
}

select_payload_profile() {
    case "$1" in
PROFILE_PAYLOAD_CASES
        *) echo "No $1 build in the installer payload."; exit 2 ;;
    esac
}

detect_profile() {
    select_payload_profile F15
    dd if="$W/payload" of="$W/profile-probe.so" bs=1 skip="$worker_offset" count="$worker_size" 2>/dev/null
    test "$(wc -c < "$W/profile-probe.so")" -eq "$worker_size"
    chmod 755 "$W/profile-probe.so"
    if LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib \
        SL_MODE=profile-probe LD_PRELOAD="$W/profile-probe.so" /bin/cat </dev/null >"$W/probe.log" 2>&1; then
        if grep -Fx 'HUD Plus profile: F15' "$W/probe.log" >/dev/null; then profile=F15; fi
        if grep -Fx 'HUD Plus profile: F30' "$W/probe.log" >/dev/null; then profile=F30; fi
    fi
    cat "$W/probe.log"
    if [ "$profile" = Auto ]; then
        echo 'HUD profile could not be detected. Defaulting to F30.'
        profile=F30
    fi
}

restart_idrive() {
    if [ 'RESTART_IDRIVE' = 1 ] && [ -x /opt/car/bin/OnOffDSICommander ]; then
        # Let SSH report completion before the reset can interrupt the session.
        (
            trap '' HUP
            sleep 2
            LD_LIBRARY_PATH=/opt/hmi/lib:/opt/hmi/otf:/boot/lib:/lib:/usr/lib:/opt/sys/lib:/opt/car/lib \
            DSI_IP_ADDRESS=160.48.199.254 DSI_APS_PARTITION_NAME=interaction \
            /opt/car/bin/OnOffDSICommander appreset
        ) </dev/null >/dev/shmem/hudplus-restart.log 2>&1 &
        echo 'iDrive restart scheduled.'
    else
        echo 'Restart iDrive to load the menu.'
    fi
}

if [ "$operation" = Verify ]; then
    find_current
    test -n "$current" || { echo 'No HUD plugin is installed.'; exit 2; }
    detected=$(installed_profile)
    case "$detected" in F15|F30) echo "Installed HUD Plus profile: $detected." ;; esac
    ls -l "$current"
    if [ -f /dev/shmem/hudplus.log ]; then tail -30 /dev/shmem/hudplus.log; fi
    if [ 'RESTART_IDRIVE' = 1 ]; then restart_idrive; fi
    exit 0
fi

mkdir "$L" || { echo 'A HUD install or restore is already in progress.'; exit 2; }
backup=
legacy_moved=
finish() {
    if [ -n "$backup" ] && [ -d "$backup" ] && [ ! -d "$P" ]; then
        mv "$backup" "$P"
    fi
    if [ -n "$legacy_moved" ] && [ -d "$SB" ] && [ ! -e "$S" ]; then
        mv "$SB" "$S"
    fi
    rm -rf "$W" "$L"
}
trap finish 0
trap 'exit 130' 1 2 15
find_current
if [ -n "$current" ] && [ -f "$current/on" ]; then
    echo 'Untick the existing HUD switch first.'
    exit 2
fi
test ! -f /dev/shmem/hudplus.pid ||
    { echo 'A HUD worker is running. Wait for it to stop.'; exit 2; }
if [ "$operation" = ReplaceShiftLight ]; then
    test -f "$S/ShiftLight.manifest" && test -f "$S/libShiftLight.so" ||
        { echo 'The expected ShiftLight plugin was not found.'; exit 2; }
    test ! -e "$S/on" && test ! -e /dev/shmem/shiftlight.pid ||
        { echo 'Turn off ShiftLight and wait for its worker to stop.'; exit 2; }
    test ! -e "$SB" || { echo "An existing ShiftLight backup is at $SB."; exit 2; }
fi
mkdir "$W"

case "$operation" in
Install|Update|ReplaceShiftLight)
    profile=$requested_profile
    if [ "$operation" = Update ]; then
        test -n "$current" || { echo 'No existing HUD Plus installation.'; exit 2; }
        detected=$(installed_profile)
        case "$detected" in
            F15|F30)
                if [ "$profile" != Auto ] && [ "$profile" != "$detected" ]; then
                    echo "HUD Plus is installed with the $detected profile. Run the universal installer or specify $detected to update."
                    exit 2
                fi
                profile=$detected
                ;;
            *)
                if [ "$profile" = Auto ]; then
                    echo 'The existing HUD Plus profile could not be identified. Specify -Vehicle F15 or -Vehicle F30 to update it.'
                    exit 2
                fi
                ;;
        esac
        existing=$(saved_connector "$P/HUDPlus.manifest")
        test -n "$existing" || { echo 'The existing HUD Plus connector is missing.'; exit 2; }
        select_connector "$existing"
    else
        test -z "$current" || { echo 'HUD Plus is already installed. Use Update.'; exit 2; }
        select_connector ''
    fi
    /bin/cat > "$W/payload"
    test "$(wc -c < "$W/payload")" -eq PAYLOAD_SIZE
    if [ "$profile" = Auto ]; then detect_profile; fi
    select_payload_profile "$profile"
    echo "Using HUD Plus profile $profile."
    mkdir "$W/stage"
    if [ -n "$current" ]; then cp -pR "$current/." "$W/stage/"; fi
    # The copied libraries can still be mapped by iDrive. Replace only the staged copies.
    rm -f "$W/stage/libHUDPlus.so" "$W/stage/hudplus-worker.so" "$W/stage/HUDPlus_ALL_Images.zip"
    dd if="$W/payload" of="$W/stage/libHUDPlus.so" bs=1 skip="$plugin_offset" count="$plugin_size" 2>/dev/null
    dd if="$W/payload" of="$W/stage/hudplus-worker.so" bs=1 skip="$worker_offset" count="$worker_size" 2>/dev/null
    dd if="$W/payload" of="$W/stage/HUDPlus_ALL_Images.zip" bs=1 skip=IMAGE_DB_OFFSET 2>/dev/null
    test "$(wc -c < "$W/stage/libHUDPlus.so")" -eq "$plugin_size"
    test "$(wc -c < "$W/stage/hudplus-worker.so")" -eq "$worker_size"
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
    grep -F 'id="158" text="HUDPLUS_VERSION"' "$W/stage/HUDPlus.xml" >/dev/null
    chmod 755 "$W/stage" "$W/stage/libHUDPlus.so" "$W/stage/hudplus-worker.so"
    echo "$profile" > "$W/stage/worker-profile"
    chmod 644 "$W/stage/HUDPlus.manifest" "$W/stage/HUDPlus.xml" "$W/stage/HUDPlus_ALL_Images.zip" "$W/stage/worker-profile"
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
    if [ "$operation" = ReplaceShiftLight ]; then
        test ! -e "$S/on" && test ! -e /dev/shmem/shiftlight.pid
        legacy_moved=1
        mv "$S" "$SB"
    fi
    mv "$W/stage" "$P"
    legacy_moved=
    backup=
    echo "HUD Plus $profile HUDPLUS_VERSION installed at $P."
    if [ "$operation" = ReplaceShiftLight ]; then
        echo "F30 worker verified at $P/hudplus-worker.so ($worker_size bytes)."
        echo "ShiftLight saved at $SB."
    fi
    if [ -n "$current" ]; then echo "Previous app saved at $U."; fi
    ;;
RestoreShiftLight)
    test -n "$current" && test -f "$SB/ShiftLight.manifest" && test ! -e "$S" ||
        { echo 'Cannot locate the installed HUD Plus and its ShiftLight backup.'; exit 2; }
    saved="$D/HUDPlusBeforeShiftLightRestore.$$"
    test ! -e "$saved"
    backup=$saved
    mv "$P" "$saved"
    mv "$SB" "$S"
    backup=
    echo "ShiftLight restored. The HUD Plus copy is at $saved."
    ;;
Uninstall)
    test -n "$current" || { echo 'HUD Plus is already uninstalled.'; echo '=== HUD Plus operation complete ==='; exit 0; }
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
    if [ "$operation" = TestWorker ]; then
        installed_size=$(wc -c < "$P/hudplus-worker.so")
        test "$installed_size" -eq WORKER_SIZE
        echo "Verified installed test worker size: $installed_size bytes."
    fi
    echo 'HUD Plus worker updated. Turn HUD+ Enable back on.'
    exit 0
    ;;
esac
finish
trap - 0
restart_idrive
echo '=== HUD Plus operation complete ==='
'@
$manifest = [IO.File]::ReadAllText((Join-Path $repoRoot 'plugin/HUDPlus.manifest')).TrimEnd()
$remote = $remote.Replace('HUDPLUS_OPERATION', $Action).
    Replace('HUDPLUS_REQUESTED_PROFILE', $requestedProfile).
    Replace('PROFILE_PAYLOAD_CASES', ($profileCases -join "`n")).
    Replace('AA_SESSION_PRIORITY', [string][int]$AASessionPriority.IsPresent).
    Replace('RESTART_IDRIVE', [string][int]$Restart.IsPresent).
    Replace('PAYLOAD_SIZE', [string]$payloadSize).
    Replace('WORKER_SIZE', [string]$workerSize).
    Replace('IMAGE_DB_OFFSET', [string]$imageDbOffset).
    Replace('IMAGE_DB_SIZE', [string]$imageDbSize).
    Replace('HUDPLUS_VERSION', $version.text).
    Replace('MANIFEST_XML', $manifest).
    Replace('MENU_XML', $menu)

$shell = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace([string][char]13, '').Replace("'", "'\''") + "'")
$options = @(
    '-T', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'PubkeyAcceptedKeyTypes=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=hmac-sha1,hmac-md5,hmac-sha2-256,hmac-sha2-512',
    '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc', "root@$HeadUnit"
)
if ($env:HUDPLUS_PASSWORD_PIPE) {
    $options = @('-o', 'PreferredAuthentications=password', '-o', 'NumberOfPasswordPrompts=1') + $options
}
$argument = '"' + $shell.Replace('"', '\"') + '"'
$parameters = @{
    FilePath = $ssh; ArgumentList = ($options + $argument); NoNewWindow = $true
    PassThru = $true; RedirectStandardOutput = $log
}
if ($payload) { $parameters.RedirectStandardInput = $payload }
$title = if ($requestedProfile -eq 'Auto') { 'HUD Plus' } else { "$requestedProfile HUD Plus" }
if ($env:HUDPLUS_PASSWORD_PIPE) {
    Write-Host "$title $Action. Connecting to $HeadUnit over ENET."
} else {
    Write-Host "$title $Action. Keep the car parked and enter the head unit password."
}
try {
    $process = Start-Process @parameters
    $exitCode = Watch-HudPlusSsh -Process $process -Log $log -CompletionMarker '=== HUD Plus operation complete ==='
    if ($exitCode) { throw "$title $Action exited with code $exitCode." }
} finally {
    if ($payload -and $Action -in 'Install','Update','ReplaceShiftLight') { Remove-Item -LiteralPath $payload }
}
