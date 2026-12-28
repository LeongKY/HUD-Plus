[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9:][a-zA-Z0-9.:-]*$')]
    [string]$HeadUnit = '169.254.199.119',
    [ValidateRange(1, 65535)][int]$Port = 22,
    [string]$BinaryPath,
    [string]$LogDirectory,
    [string]$SshPath,
    [ValidateSet('COMFORT', 'SPORT', 'SPORT+', 'SPORT IND', 'ECO PRO', 'ECO IND')][string]$DriveMode = 'SPORT',
    [ValidateSet('UploadRun', 'Install', 'RunInstalled', 'Uninstall')][string]$Action = 'UploadRun',
    [switch]$RecoverStaleLock
)

$ErrorActionPreference = 'Stop'
if ($RecoverStaleLock -and $Action -notin @('Install', 'Uninstall')) {
    throw '-RecoverStaleLock requires -Action Install or Uninstall.'
}
$upload = $Action -in @('UploadRun', 'Install')
$binaryLength = 0
$parts = @()
$installLayout = @()
if ($upload) {
    if (!$BinaryPath) { $BinaryPath = Join-Path $PSScriptRoot '../out/g30-hud-trial/hudplus-g30-trial' }
    $binary = Get-Item -LiteralPath $BinaryPath
    if ($binary.PSIsContainer -or $binary.Length -eq 0) {
        throw 'Select the built QNX hudplus-g30-trial executable.'
    }
    $binaryLength = $binary.Length
    if ($Action -eq 'Install') {
        $parts = @(
            $binary.FullName
            (Join-Path $PSScriptRoot '../out/g30-hud-trial/libHUDPlusG30.so')
            (Join-Path $PSScriptRoot '../plugin/HUDPlusG30.manifest')
            (Join-Path $PSScriptRoot '../plugin/HUDPlus.xml')
            (Join-Path $PSScriptRoot '../out/g30-hud-trial/HUDPlusG30_ALL_Images.zip')
        )
        $binaryLength = 0
        $names = 'hudplus-g30-trial', 'libHUDPlusG30.so', 'manifest-template', 'menu-template', 'HUDPlusG30_ALL_Images.zip'
        for ($i = 0; $i -lt $parts.Count; $i++) {
            $part = Get-Item -LiteralPath $parts[$i]
            if ($part.PSIsContainer -or $part.Length -eq 0) { throw "Invalid prerelease file $($parts[$i])" }
            $parts[$i] = $part.FullName
            $installLayout += ('    unpack {0} {1} {2} || exit 4' -f $binaryLength, $part.Length, $names[$i])
            $binaryLength += $part.Length
        }
    }
}
if ($SshPath) {
    $ssh = (Get-Command $SshPath -CommandType Application).Source
} else {
    . (Join-Path $PSScriptRoot 'Watch-HudPlusSsh.ps1')
    $ssh = Find-HudPlusSsh
}
$hostKeys = '+ssh-rsa'
if ((& $ssh -Q key) -contains 'ssh-dss') { $hostKeys += ',ssh-dss' }

if (!$LogDirectory) { $LogDirectory = Join-Path $PSScriptRoot '../out/g30-hud-trial/logs' }
[void](New-Item -ItemType Directory -Force -Path $LogDirectory)
$logDirectoryPath = (Resolve-Path -LiteralPath $LogDirectory).Path
$runId = [guid]::NewGuid().ToString('N')
$name = 'g30-hud-trial-{0}-{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), $runId.Substring(0, 8)
$log = Join-Path $logDirectoryPath "$name.log"
$stderr = Join-Path $logDirectoryPath "$name.stderr.log"

# Redirect the binary file to OpenSSH without passing it through a PowerShell text pipeline.
$remote = @'
if [ $(uname -n) != hu-omap ]; then echo 'Connect to the NBT Evo hu-omap node over ENET.' >&2; exit 2; fi
umask 077
work=/var/opt/hmi/data/ID5/.hudplus-g30-operation
plugins=/var/opt/hmi/data/ID5/Plugins
install=$plugins/HUDPlusG30
installed=$install/hudplus-g30-trial
payload=$work/upload
pause=/dev/shmem/hudplus-g30-pause
stage=$plugins/.hudplus-g30-stage.$$
backup=$plugins/.hudplus-g30-backup.$$

remove_empty_directory() {
    [ -d "$1" ] && [ ! -L "$1" ] || return 1
    for entry in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        if [ -e "$entry" ] || [ -L "$entry" ]; then return 1; fi
    done
    rm -r "$1"
}
remove_plugin_files() {
    [ ! -L "$1" ] || return 1
    [ -d "$1" ] || return 0
    for file in hudplus-g30-trial libHUDPlusG30.so HUDPlusG30.manifest HUDPlusG30.xml HUDPlusG30_ALL_Images.zip manifest-template menu-template on shift-indicator-off night-mode minimal-style sport-only shift-rpm rev-max-rpm sport-tyres boot_pending boot_strikes disabled starts events.log; do
        rm -f "$1/$file" || return 1
    done
    remove_empty_directory "$1" || echo "Directory kept at $1 because it could not be removed empty."
}
cleanup() {
    if [ -d $backup ] && [ ! -e $install ]; then mv $backup $install; fi
    remove_plugin_files $stage
    rm -f $payload $pause
    remove_empty_directory $work
}
if [ TRIAL_ACTION != runinstalled ]; then
    if [ RECOVER_STALE_LOCK = 1 ] && [ -d $work ]; then
        if [ -e $pause ] || ! remove_empty_directory $work; then
            echo 'The lock is not an empty legacy lock or a maintenance pause is active. No lock was removed.' >&2
            exit 3
        fi
        echo 'Removed the empty legacy G30 operation lock.'
    fi
    mkdir $work || {
        echo 'Could not acquire the G30 operation lock. Close all other launchers before recovering a stale lock.' >&2
        exit 3
    }
    trap 'result=$?; if ! cleanup && [ "$result" -eq 0 ]; then echo "Could not clean up the G30 operation lock." >&2; result=4; fi; exit "$result"' 0
    trap 'exit 129' 1
    trap 'exit 130' 2
    trap 'exit 143' 15
fi
case TRIAL_ACTION in
  uploadrun|install)
    cat > $payload || exit 4
    if [ $(wc -c < $payload) -ne TRIAL_BYTES ]; then echo 'Upload size check failed.' >&2; exit 4; fi
    ;;
esac
unpack() {
    dd if=$payload of="$stage/$3" bs=1 skip="$1" count="$2" 2>/dev/null &&
        [ "$(wc -c < "$stage/$3")" -eq "$2" ]
}
automatic_pid() {
    [ -r /dev/shmem/hudplus-g30-service.pid ] || return 1
    read pid < /dev/shmem/hudplus-g30-service.pid || return 1
    case "$pid" in ''|*[!0-9]*|0|1) return 1 ;; esac
    kill -0 "$pid" 2>/dev/null
}
pause_automatic() {
    : > $pause || return 1
    remaining=20
    while automatic_pid; do
        if [ "$remaining" -eq 0 ]; then
            echo 'The automatic HUD did not stop. Retry after restarting iDrive.' >&2
            return 1
        fi
        remaining=$((remaining - 1))
        sleep 1
    done
}
case TRIAL_ACTION in
  install)
    if [ -f $plugins/HUDPlus/HUDPlus.manifest ]; then
        echo 'An F15 or F30 HUD Plus profile is installed. Remove it using its profile before installing G30.' >&2
        exit 4
    fi
    mkdir -p $plugins || exit 4
    mkdir $stage || exit 4
TRIAL_INSTALL_LAYOUT
    if [ -e $install ] && [ ! -f $install/HUDPlusG30.manifest ]; then
        echo 'The existing G30 plugin folder has no HUD Plus manifest.' >&2; exit 4
    fi
    used=' '
    for manifest in $plugins/*/*.manifest /var/opt/hmi/data/ID5/PluginsCoded/*/*.manifest \
        /opt/hmi/ID5/data/ro/Plugins/*/*.manifest /opt/hmi/ID5/data/ro/PluginsCoded/*/*.manifest; do
        [ -f "$manifest" ] && [ "$manifest" != $install/HUDPlusG30.manifest ] || continue
        ids=$(sed -n 's/.*<id>[[:space:]]*\([0-9][0-9]*\)[[:space:]]*<\/id>.*/\1/p' "$manifest") || exit 4
        for id in $ids; do used="$used$id "; done
    done
    connector=
    if [ -f $install/HUDPlusG30.manifest ]; then
        previous=$(sed -n 's/.*<id>[[:space:]]*\([0-9][0-9]*\)[[:space:]]*<\/id>.*/\1/p' $install/HUDPlusG30.manifest)
        case "$previous" in
            23[0-9]) case "$used" in *" $previous "*) ;; *) connector=$previous ;; esac ;;
        esac
    fi
    for candidate in 230 231 232 233 234 235 236 237 238 239; do
        [ -z "$connector" ] || break
        case "$used" in *" $candidate "*) continue ;; esac
        connector=$candidate
        break
    done
    if [ -z "$connector" ]; then echo 'No free HUD Plus iDrive connector.' >&2; exit 4; fi
    sed "s/G30_CONNECTOR_ID/$connector/g" $stage/manifest-template > $stage/HUDPlusG30.manifest || exit 4
    sed -e 's/text="HUD Plus"/text="HUD Plus G30"/g' -e 's/Only in SPORT and SPORT+/Only in SPORT modes/' \
        $stage/menu-template > $stage/HUDPlusG30.xml || exit 4
    rm -f $stage/manifest-template $stage/menu-template || exit 4
    chmod 755 $stage $stage/libHUDPlusG30.so || exit 4
    chmod 644 $stage/HUDPlusG30.manifest $stage/HUDPlusG30.xml $stage/HUDPlusG30_ALL_Images.zip || exit 4
    chmod 700 $stage/hudplus-g30-trial || exit 4
    pause_automatic || exit 4
    if [ -e $install/on ] || ! grep -Eq 'HUD( Plus|\+) Enable' $install/HUDPlusG30.xml 2>/dev/null; then
        (: > $stage/on && chmod 644 $stage/on) || exit 4
    fi
    for setting in shift-indicator-off night-mode minimal-style sport-only shift-rpm rev-max-rpm sport-tyres starts events.log; do
        if [ -f "$install/$setting" ]; then
            cp -p "$install/$setting" "$stage/$setting" || exit 4
        fi
    done
    if [ -d $install ]; then mv $install $backup || exit 4; fi
    mv $stage $install || exit 4
    remove_plugin_files $backup || echo "Previous files remain at $backup."
    echo 'HUD Plus G30 installed. Restart iDrive to load the automatic HUD.'
    exit 0
    ;;
  uninstall)
    if [ -e $install ] && [ ! -f $install/HUDPlusG30.manifest ]; then
        echo 'The existing G30 plugin folder has no HUD Plus manifest.' >&2; exit 4
    fi
    pause_automatic || exit 4
    remove_plugin_files $install || exit 4
    echo 'HUD Plus G30 prerelease removed. Restart iDrive to unload the data plugin.'
    exit 0
    ;;
  runinstalled)
    if [ -e $work ]; then echo 'The G30 operation lock is present. Collecting status without changing it.'; fi
    if [ -e $pause ]; then echo 'The G30 maintenance pause is active.'; fi
    if [ ! -f $installed ] || [ ! -f $install/HUDPlusG30.manifest ]; then
        echo 'Install the HUD Plus G30 prerelease first.' >&2; exit 4
    fi
    if automatic_pid; then
        echo "Automatic HUD worker is running (PID $pid)."
    elif [ -e $install/on ]; then
        echo 'Automatic HUD is enabled. Restart iDrive if the worker has not started.'
    else
        echo 'Automatic HUD is disabled in the iDrive HUD Plus G30 menu.'
    fi
    if [ -r /dev/shmem/hudplus-g30-service.log ]; then
        tail -n 120 /dev/shmem/hudplus-g30-service.log
    fi
    result=0
    ;;
  uploadrun)
    chmod 700 $payload || exit 4
    echo 'Running HUD Plus sample at 3200 RPM in Park with TRIAL_DRIVE_MODE.'
    $payload --parked-no-route 3200 P 'TRIAL_DRIVE_MODE'
    result=$?
    ;;
esac
echo
echo '--- Head unit HUD log (may include earlier trials) ---'
if [ -r /dev/shmem/hudplus-g30-trial.log ]; then
  cat /dev/shmem/hudplus-g30-trial.log
else
  echo 'The head unit did not produce a HUD log.'
fi
if [ -r /dev/shmem/hudplus-g30-cds.log ]; then
  echo '--- G30 iDrive data plugin log ---'
  cat /dev/shmem/hudplus-g30-cds.log
fi
exit $result
'@
$remote = $remote.Replace('TRIAL_INSTALL_LAYOUT', ($installLayout -join [char]10))
$remote = $remote.Replace('TRIAL_BYTES', [string]$binaryLength).Replace([string][char]13, '')
$remote = $remote.Replace('TRIAL_ACTION', $Action.ToLowerInvariant())
$remote = $remote.Replace('RECOVER_STALE_LOCK', [string][int][bool]$RecoverStaleLock)
$remote = $remote.Replace('TRIAL_DRIVE_MODE', $DriveMode.ToUpperInvariant())
$command = '"' + $remote.Replace('"', '\"') + '"'
$options = @(
    '-T', '-p', $Port, '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new',
    '-o', "HostKeyAlgorithms=$hostKeys", '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=+hmac-sha1', '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc',
    "root@$HeadUnit"
)
if ($env:HUDPLUS_PASSWORD_PIPE) {
    $options = @('-o', 'PreferredAuthentications=password', '-o', 'NumberOfPasswordPrompts=1') + $options
}

Write-Host 'Keep the car parked with the HUD enabled and BMW and phone navigation cancelled.'
if ($Action -eq 'UploadRun') {
    Write-Host "Watch for the rev bar, P and $($DriveMode.ToUpperInvariant()) during the 25-second trial after setup."
}
Write-Host "Saving the run log to $log"
$stream = @{ RedirectStandardOutput = $log; RedirectStandardError = $stderr }
$installPayload = $null
try {
    if ($Action -eq 'Install') {
        $installPayload = Join-Path $logDirectoryPath "$name.upload"
        $output = [IO.File]::Create($installPayload)
        try {
            foreach ($part in $parts) {
                $inputFile = [IO.File]::OpenRead($part)
                try { $inputFile.CopyTo($output) } finally { $inputFile.Dispose() }
            }
        } finally { $output.Dispose() }
        $stream.RedirectStandardInput = $installPayload
    } elseif ($upload) {
        $stream.RedirectStandardInput = $binary.FullName
    } else {
        $options = @('-n') + $options
    }
    $process = Start-Process -FilePath $ssh -ArgumentList ($options + $command) -NoNewWindow -Wait -PassThru @stream
} finally {
    if ($installPayload) { Remove-Item -LiteralPath $installPayload -ErrorAction SilentlyContinue }
}

if ((Get-Item -LiteralPath $stderr).Length -gt 0) {
    Add-Content -LiteralPath $log -Value ([Environment]::NewLine + '--- SSH and trial errors ---')
    $errors = Get-Content -LiteralPath $stderr
    Add-Content -LiteralPath $log -Value $errors
    if ($process.ExitCode) { $errors | Write-Host }
}
Remove-Item -LiteralPath $stderr
Write-Host "Run log saved to $log"
if ($process.ExitCode -eq 3 -and !$RecoverStaleLock -and $Action -in @('Install', 'Uninstall')) {
    Write-Host 'The operation lock blocked this attempt. Use the launcher to confirm recovery of an empty legacy lock.'
    exit 3
}
if ($process.ExitCode) {
    throw "The G30 trial exited with code $($process.ExitCode). See the saved run log."
}
if ($Action -eq 'UploadRun') {
    Write-Host 'Check the windshield result. A successful run only confirms the frame was posted.'
} else {
    Get-Content -LiteralPath $log | Write-Host
}
