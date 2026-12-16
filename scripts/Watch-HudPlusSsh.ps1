# SPDX-License-Identifier: MIT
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
