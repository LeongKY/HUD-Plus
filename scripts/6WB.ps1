[CmdletBinding()]
param([ValidateSet('Install','Status','Uninstall')][string]$Action='Status',
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9.-]*$')][string]$HeadUnit='169.254.199.99')
$ErrorActionPreference='Stop'
$ssh=(Get-Command ssh.exe -CommandType Application | Select-Object -First 1).Source
$logs=Join-Path $PSScriptRoot 'logs'
[void](New-Item -ItemType Directory -Force -Path $logs)
$run=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$stdout=Join-Path $logs "$run-$Action.log"
$stderr=Join-Path $logs "$run-ssh.log"
$remote=(Get-Content (Join-Path $PSScriptRoot '6WB.ksh') -Raw).Replace('ACTION_TOKEN',$Action).Replace([string][char]13,'')
$payload=Join-Path $PSScriptRoot '6WB.bin'
$inputArgs=@{}
if ($Action -eq 'Install') {
    if ((Get-FileHash $payload).Hash -ne 'PLUGIN_HASH') {throw 'Damaged 6WB payload.'}
    $inputArgs.RedirectStandardInput=$payload
}
$command = 'case $(uname -n) in hu-jacinto*) set -- on -f hu-omap;; *) set --;; esac; exec "$@" /bin/ksh -c ' +
    ("'" + $remote.Replace("'", "'\''") + "'")
$argsForSsh = @('-T', '-o', 'ConnectTimeout=8', '-o', 'StrictHostKeyChecking=ask',
    '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'MACs=+hmac-sha1', "root@$HeadUnit",
    ('"' + $command.Replace('"', '\"') + '"'))
Write-Host "6WB $Action via $HeadUnit. Remain parked."
$p=Start-Process -FilePath $ssh -ArgumentList $argsForSsh -NoNewWindow -Wait -PassThru @inputArgs -RedirectStandardOutput $stdout -RedirectStandardError $stderr
Get-Content $stdout
Write-Host "Logs saved in $logs"
if ($p.ExitCode) { Get-Content $stderr; throw "6WB $Action failed with SSH exit $($p.ExitCode). See logs." }
