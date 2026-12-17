# SPDX-License-Identifier: MIT
function Find-HudPlusSsh {
    # ssh -V writes to stderr, including when the command succeeds.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $minimumVersion = if ($env:HUDPLUS_PASSWORD_PIPE) { [version]'8.5' } else { [version]'7.6' }
    $candidates = @(
        (Join-Path $env:WINDIR 'Sysnative\OpenSSH\ssh.exe')
        (Join-Path $env:WINDIR 'System32\OpenSSH\ssh.exe')
        (Get-Command ssh.exe -CommandType Application -All -ErrorAction SilentlyContinue).Source
    )
    foreach ($candidate in ($candidates | Select-Object -Unique)) {
        if (!$candidate -or !(Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $banner = (& $candidate -V 2>&1 | Out-String)
        if ($LASTEXITCODE -eq 0 -and $banner -match '\bOpenSSH(?:_for_Windows)?_(\d+\.\d+)' -and
            [version]$Matches[1] -ge $minimumVersion) {
            return $candidate
        }
    }
    throw "HUD Plus requires OpenSSH Client $minimumVersion or newer for this operation. Enable OpenSSH Client in Windows Optional Features or install a newer Win32-OpenSSH client and reopen the installer."
}

function Watch-HudPlusSsh($Process, [string]$Log, [string]$CompletionMarker) {
    # Windows PowerShell can lose the exit code of a redirected child if its handle is opened only after it exits.
    $null = $Process.Handle
    $stream = [IO.File]::Open($Log, 'Open', 'Read', 'ReadWrite')
    try {
        $reader = [IO.StreamReader]::new($stream)
        $tail = ''
        $completed = $null
        $marker = '(?m)^' + [regex]::Escape($CompletionMarker) + '\r?\n'
        while (!$Process.HasExited) {
            $output = $reader.ReadToEnd()
            if ($output.Length) {
                Write-Host $output -NoNewline
                $tail += $output
                if ($CompletionMarker -and !$completed -and $tail -match $marker) {
                    $completed = [Diagnostics.Stopwatch]::StartNew()
                }
                $tail = $tail.Substring([Math]::Max(0, $tail.Length - 256))
            }
            # The head unit can report success but leave the SSH channel open after the restart.
            if ($completed -and $completed.Elapsed.TotalSeconds -ge 4) {
                try {
                    if (!$Process.HasExited) { $Process.Kill() }
                } catch [InvalidOperationException] {
                    if (!$Process.HasExited) { throw }
                }
                break
            }
            Start-Sleep -Milliseconds 150
        }
        $Process.WaitForExit()
        $output = $reader.ReadToEnd()
        if ($output.Length) { Write-Host $output -NoNewline }
        if ($completed -or ($CompletionMarker -and ($tail + $output) -match $marker)) { return 0 }
        $exitCode = $Process.ExitCode
        if ($null -eq $exitCode) { throw 'OpenSSH exited without reporting an exit code.' }
        return $exitCode
    } finally {
        $stream.Dispose()
        $Process.Dispose()
    }
}
