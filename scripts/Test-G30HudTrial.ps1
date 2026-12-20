[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9.-]*$')]
    [string]$HeadUnit = '169.254.199.119',
    [ValidateRange(1, 65535)][int]$Port = 22,
    [string]$BinaryPath,
    [string]$LogDirectory,
    [string]$SshPath = 'ssh.exe',
    [ValidateSet('COMFORT', 'SPORT', 'SPORT+', 'ECO PRO')][string]$DriveMode = 'SPORT',
    [ValidateSet('UploadRun', 'Install', 'RunInstalled', 'Uninstall')][string]$Action = 'UploadRun'
)

$ErrorActionPreference = 'Stop'
$upload = $Action -in @('UploadRun', 'Install')
$binaryLength = 0
if ($upload) {
    if (!$BinaryPath) { $BinaryPath = Join-Path $PSScriptRoot '../out/g30-hud-trial/hudplus-g30-trial' }
    $binary = Get-Item -LiteralPath $BinaryPath
    if ($binary.PSIsContainer -or $binary.Length -eq 0) {
        throw 'Select the built QNX hudplus-g30-trial executable.'
    }
    $binaryLength = $binary.Length
}
$ssh = (Get-Command $SshPath -CommandType Application).Source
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
work=/dev/shmem/hudplus-g30-upload.lock
mkdir $work || { echo 'The G30 runner lock already exists or cannot be created.' >&2; exit 3; }
install=/var/opt/hmi/data/ID5/HUDPlus-G30-Prerelease
installed=$install/hudplus-g30-trial
stage=$work/hudplus-g30-trial
trap 'rm -f $stage; rmdir $work' 0
trap 'exit 129' 1
trap 'exit 130' 2
trap 'exit 143' 15
case TRIAL_ACTION in
  install)
    mkdir -p $install || exit 4
    stage=$install/.hudplus-g30-trial.new
    ;;
  uninstall)
    rm -f $installed || exit 4
    if [ -d $install ]; then rmdir $install 2>/dev/null || true; fi
    echo 'HUD Plus G30 prerelease removed.'
    exit 0
    ;;
esac
case TRIAL_ACTION in
  uploadrun|install)
    cat > $stage || exit 4
    if [ $(wc -c < $stage) -ne TRIAL_BYTES ]; then echo 'Upload size check failed.' >&2; exit 4; fi
    chmod 700 $stage || exit 4
    ;;
esac
case TRIAL_ACTION in
  install)
    mv -f $stage $installed || exit 4
    echo 'HUD Plus G30 prerelease installed. Use RunInstalled to start a parked trial.'
    exit 0
    ;;
  runinstalled)
    file=$installed
    if [ ! -x $file ]; then echo 'Install the HUD Plus G30 prerelease first.' >&2; exit 4; fi
    ;;
  uploadrun)
    file=$stage
    ;;
esac
echo 'Running HUD Plus trial at 3200 RPM in Park with TRIAL_DRIVE_MODE using synthetic cluster guidance.'
$file --parked-no-route 3200 P 'TRIAL_DRIVE_MODE'
result=$?
echo
echo '--- Head unit HUD log (may include earlier trials) ---'
if [ -r /dev/shmem/hudplus-g30-trial.log ]; then
  cat /dev/shmem/hudplus-g30-trial.log
else
  echo 'The head unit did not produce a HUD log.'
fi
exit $result
'@
# The remote script is one OpenSSH argument and contains no double quotes.
$remote = $remote.Replace('TRIAL_BYTES', [string]$binaryLength).Replace([string][char]13, '')
$remote = $remote.Replace('TRIAL_ACTION', $Action.ToLowerInvariant())
$remote = $remote.Replace('TRIAL_DRIVE_MODE', $DriveMode.ToUpperInvariant())
$command = '"' + $remote + '"'
$options = @(
    '-T', '-p', $Port, '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=ask',
    '-o', "HostKeyAlgorithms=$hostKeys", '-o', 'PubkeyAcceptedAlgorithms=+ssh-rsa',
    '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1',
    '-o', 'MACs=+hmac-sha1', '-o', 'Ciphers=+aes128-cbc,aes256-cbc,3des-cbc',
    "root@$HeadUnit"
)

Write-Host 'Keep the car parked with the HUD enabled and BMW and phone navigation cancelled.'
if ($Action -in @('UploadRun', 'RunInstalled')) {
    Write-Host "Watch for the rev bar, P and $($DriveMode.ToUpperInvariant()) during the 25-second trial after setup."
}
Write-Host "Saving the run log to $log"
$stream = @{ RedirectStandardOutput = $log; RedirectStandardError = $stderr }
if ($upload) {
    $stream.RedirectStandardInput = $binary.FullName
} else {
    $options = @('-n') + $options
}
$process = Start-Process -FilePath $ssh -ArgumentList ($options + $command) -NoNewWindow -Wait -PassThru @stream

if ((Get-Item -LiteralPath $stderr).Length -gt 0) {
    Add-Content -LiteralPath $log -Value ([Environment]::NewLine + '--- SSH and trial errors ---')
    $errors = Get-Content -LiteralPath $stderr
    Add-Content -LiteralPath $log -Value $errors
    if ($process.ExitCode) { $errors | Write-Host }
}
Remove-Item -LiteralPath $stderr
Write-Host "Run log saved to $log"
if ($process.ExitCode) {
    throw "The G30 trial exited with code $($process.ExitCode). See the saved run log."
}
if ($Action -in @('UploadRun', 'RunInstalled')) {
    Write-Host 'Check the windshield result. A successful run only confirms the frame was posted.'
} else {
    Get-Content -LiteralPath $log | Write-Host
}
