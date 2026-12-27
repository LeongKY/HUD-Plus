# SPDX-License-Identifier: MIT
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$menuPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'plugin/HUDPlus.xml'
$menu = [xml][IO.File]::ReadAllText($menuPath)
$version = $menu.SelectSingleNode('//label[@id="158"]').GetAttribute('text').ToLowerInvariant()
$form = [Windows.Forms.Form]::new()
$form.Text = "HUD Plus Installer $version - @LeongKY"
$form.ClientSize = [Drawing.Size]::new(450, 550)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.AutoScaleMode = 'Dpi'
$form.MaximizeBox = $false

function Add-Label([string]$Text, [int]$Y, [int]$Height) {
    $label = [Windows.Forms.Label]::new()
    $label.Text = $Text
    $label.SetBounds(20, $Y, 410, $Height)
    $form.Controls.Add($label)
    return $label
}

$null = Add-Label 'Park the car, switch on iDrive, and connect the ENET cable. Turn off HUD+ Enable before updating or uninstalling.' 18 42
(Add-Label 'Head unit address' 71 20).Width = 146
$address = [Windows.Forms.TextBox]::new()
$address.Text = '169.254.199.99'
$address.SetBounds(172, 68, 258, 24)
$form.Controls.Add($address)

(Add-Label 'HUD profile' 109 20).Width = 146
$profile = [Windows.Forms.ComboBox]::new()
$profile.DropDownStyle = 'DropDownList'
$profile.SetBounds(172, 104, 258, 24)
$profile.Items.AddRange(@('Automatic (F30 fallback)', 'F15', 'F30', 'G30'))
$profile.SelectedIndex = 0
$form.Controls.Add($profile)

(Add-Label 'SSH password' 150 20).Width = 146
$password = [Windows.Forms.TextBox]::new()
$password.UseSystemPasswordChar = $true
$password.SetBounds(172, 146, 258, 24)
$form.Controls.Add($password)

$install = [Windows.Forms.Button]::new()
$install.Text = 'Install'
$install.SetBounds(20, 193, 132, 36)
$form.Controls.Add($install)
$update = [Windows.Forms.Button]::new()
$update.Text = 'Update'
$update.SetBounds(159, 193, 132, 36)
$form.Controls.Add($update)
$uninstall = [Windows.Forms.Button]::new()
$uninstall.Text = 'Uninstall'
$uninstall.SetBounds(298, 193, 132, 36)
$form.Controls.Add($uninstall)
$getLogs = [Windows.Forms.Button]::new()
$getLogs.Text = 'Get logs'
$getLogs.SetBounds(20, 242, 410, 34)
$form.Controls.Add($getLogs)

$status = Add-Label 'Keep the profile on Automatic for updates.' 292 42
$activity = [Windows.Forms.TextBox]::new()
$activity.Multiline = $true
$activity.ReadOnly = $true
$activity.ScrollBars = 'Vertical'
$activity.SetBounds(20, 342, 410, 188)
$form.Controls.Add($activity)
$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 250
$script:installerProcess = $null
$script:installerAction = $null
$script:installerIsG30 = $false
$script:g30RecoveryAction = $null
$script:defaultAddress = '169.254.199.99'
$script:passwordRequest = $null
$script:askPassPath = $null
$script:installerOutput = @()

function Set-InstallerControls([bool]$Enabled) {
    $address.Enabled = $Enabled
    $profile.Enabled = $Enabled
    $password.Enabled = $Enabled
    $install.Enabled = $Enabled
    $update.Enabled = $Enabled
    $uninstall.Enabled = $Enabled
    $getLogs.Enabled = $Enabled
}

function Clear-PasswordRequest {
    if ($script:passwordRequest) {
        $request = $script:passwordRequest
        $script:passwordRequest = $null
        [Array]::Clear($request.Bytes, 0, $request.Bytes.Length)
        $request.Pipe.Dispose()
    }
}

function Read-InstallerOutput {
    foreach ($output in $script:installerOutput) {
        $text = $output.Reader.ReadToEnd()
        if ($text.Length) { $activity.AppendText($text.Replace("`r`n", "`n").Replace("`n", "`r`n")) }
    }
}

function Clear-InstallerOutput {
    foreach ($output in $script:installerOutput) {
        $output.Reader.Dispose()
        Remove-Item -LiteralPath $output.Path -ErrorAction SilentlyContinue
    }
    $script:installerOutput = @()
}

function Show-InstallerResult([string]$Title, [Windows.Forms.MessageBoxIcon]$Icon) {
    [void][Windows.Forms.MessageBox]::Show($form, $status.Text, $Title, 'OK', $Icon)
}

function Prepare-PasswordRequest {
    if (!$script:askPassPath) {
        $helper = Join-Path ([IO.Path]::GetTempPath()) "HUDPlusAskPass-$([Guid]::NewGuid()).exe"
        Add-Type -Path (Join-Path $PSScriptRoot 'HudPlusAskPass.cs') -OutputAssembly $helper -OutputType ConsoleApplication
        $script:askPassPath = $helper
    }
    $name = "HUDPlus-$([Guid]::NewGuid())"
    $security = [IO.Pipes.PipeSecurity]::new()
    $security.SetAccessRuleProtection($true, $false)
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $security.AddAccessRule([IO.Pipes.PipeAccessRule]::new($user, 'FullControl', 'Allow'))
    $pipe = [IO.Pipes.NamedPipeServerStream]::new($name, 'Out', 1, 'Byte', 'Asynchronous', 0, 4096, $security)
    try {
        $script:passwordRequest = @{
            Name = $name
            Pipe = $pipe
            Pending = $pipe.BeginWaitForConnection($null, $null)
            Bytes = [Text.Encoding]::UTF8.GetBytes($password.Text + "`n")
        }
    } catch {
        $pipe.Dispose()
        throw
    } finally {
        $password.Clear()
    }
}

function Start-InstallerAction([ValidateSet('Install', 'Update', 'Uninstall', 'Get logs')][string]$Action) {
    $headUnit = $address.Text.Trim()
    if ($headUnit -notmatch '^[a-zA-Z0-9:][a-zA-Z0-9.:-]*$') {
        $status.Text = 'Enter a valid head unit address.'
        $address.Focus() | Out-Null
        return
    }
    if (!$password.TextLength) {
        $status.Text = 'Enter the head unit password.'
        $password.Focus() | Out-Null
        return
    }
    $isG30 = $profile.SelectedItem -eq 'G30'
    if ($isG30) {
        $g30Action = switch ($Action) {
            'Get logs' { 'RunInstalled' }
            'Uninstall' { 'Uninstall' }
            default { 'Install' }
        }
        $arguments = "-NoProfile -ExecutionPolicy Bypass -File .\Test-G30HudTrial.ps1 -Action $g30Action -HeadUnit $headUnit"
        if ($script:g30RecoveryAction -eq $Action) { $arguments += ' -RecoverStaleLock' }
        $program = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    } elseif ($Action -eq 'Get logs') {
        $arguments = "/d /c .\Get-F15HudPlusDriveLog.cmd -HeadUnit $headUnit -Vehicle Auto"
    } else {
        $arguments = "/d /c .\Install-HudPlus.cmd -Action $Action -HeadUnit $headUnit -Restart"
        if ($Action -in 'Install', 'Update' -and $profile.SelectedIndex -gt 0) {
            $arguments += " -Vehicle $($profile.SelectedItem)"
        }
    }
    if (!$isG30) { $program = "$env:SystemRoot\System32\cmd.exe" }
    $script:g30RecoveryAction = $null
    $previousEnvironment = @{}
    $activity.Clear()
    try {
        Prepare-PasswordRequest
        $childEnvironment = @{
            HUDPLUS_GUI_CHILD = '1'
            SSH_ASKPASS = $script:askPassPath
            SSH_ASKPASS_REQUIRE = 'force'
            HUDPLUS_PASSWORD_PIPE = $script:passwordRequest.Name
        }
        foreach ($name in $childEnvironment.Keys) {
            $previousEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, $childEnvironment[$name])
        }
        $paths = @(1, 2 | ForEach-Object { [IO.Path]::GetTempFileName() })
        foreach ($path in $paths) {
            $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
            $script:installerOutput += @{ Path = $path; Reader = [IO.StreamReader]::new($stream) }
        }
        $script:installerProcess = Start-Process -FilePath $program `
            -ArgumentList $arguments -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru `
            -RedirectStandardOutput $paths[0] -RedirectStandardError $paths[1]
        $null = $script:installerProcess.Handle
    } catch {
        Clear-PasswordRequest
        Clear-InstallerOutput
        $password.Clear()
        $status.Text = 'Could not start the installer.'
        $activity.Text = $_.Exception.Message
        return
    } finally {
        foreach ($name in $previousEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $previousEnvironment[$name])
        }
    }
    $script:installerAction = $Action
    $script:installerIsG30 = $isG30
    Set-InstallerControls $false
    $status.Text = "$Action in progress."
    $timer.Start()
}

$profile.Add_SelectedIndexChanged({
    $newAddress = if ($profile.SelectedItem -eq 'G30') { '169.254.199.119' } else { '169.254.199.99' }
    if ($address.Text -eq $script:defaultAddress) { $address.Text = $newAddress }
    $script:defaultAddress = $newAddress
    $script:g30RecoveryAction = $null
    $status.Text = if ($profile.SelectedItem -eq 'G30') { 'Select G30 for updates, logs, and removal of a G30 installation.' } else { 'Keep the profile on Automatic for updates.' }
})
$install.Add_Click({ Start-InstallerAction Install })
$update.Add_Click({ Start-InstallerAction Update })
$uninstall.Add_Click({ Start-InstallerAction Uninstall })
$getLogs.Add_Click({ Start-InstallerAction 'Get logs' })
$timer.Add_Tick({
    if ($script:passwordRequest -and $script:passwordRequest.Pending.IsCompleted) {
        $request = $script:passwordRequest
        try {
            $request.Pipe.EndWaitForConnection($request.Pending)
            $request.Pipe.Write($request.Bytes, 0, $request.Bytes.Length)
        } catch [IO.IOException] {
            $status.Text = 'SSH could not read the password.'
        } finally {
            Clear-PasswordRequest
        }
    }
    Read-InstallerOutput
    if (!$script:installerProcess.HasExited) { return }
    $timer.Stop()
    $script:installerProcess.WaitForExit()
    $exitCode = $script:installerProcess.ExitCode
    $script:installerProcess.Dispose()
    $script:installerProcess = $null
    Clear-PasswordRequest
    Read-InstallerOutput
    Clear-InstallerOutput
    Set-InstallerControls $true
    if ($null -eq $exitCode) {
        $status.Text = "$script:installerAction ended without reporting a result. See the details below."
        Show-InstallerResult 'HUD Plus installer' Warning
    } elseif ($exitCode -eq 3 -and $script:installerIsG30 -and $script:installerAction -ne 'Get logs') {
        $answer = [Windows.Forms.MessageBox]::Show($form,
            'Close all other HUD Plus installers before continuing. Allow recovery of an empty legacy G30 installer lock?',
            'G30 installer lock', 'YesNo', 'Warning', 'Button2')
        if ($answer -eq 'Yes') {
            $script:g30RecoveryAction = $script:installerAction
            $status.Text = "Re-enter the SSH password and click $script:installerAction again to recover the lock."
        } else {
            $status.Text = 'The G30 installer lock is still present.'
        }
    } elseif ($exitCode -ne 0) {
        $status.Text = "$script:installerAction failed (exit code $exitCode). See the details below."
        Show-InstallerResult 'HUD Plus installer' Error
    } elseif ($script:installerAction -eq 'Get logs') {
        $status.Text = if ($script:installerIsG30) { 'G30 log saved under out\g30-hud-trial\logs.' } else { 'Log saved as HUD-Plus-drive-diagnostic-*.log in the HUD Plus folder.' }
        Show-InstallerResult 'Done' Information
    } else {
        $status.Text = if ($script:installerIsG30) { "$script:installerAction completed. Restart iDrive to apply the G30 changes." } else { "$script:installerAction completed. If iDrive stays on, hold the volume knob until the screen goes dark." }
        Show-InstallerResult 'Done' Information
    }
})
$form.Add_FormClosing({
    param($sender, $eventArgs)
    if ($script:installerProcess) { $eventArgs.Cancel = $true }
})

try {
    [void]$form.ShowDialog()
} finally {
    $timer.Dispose()
    Clear-PasswordRequest
    Clear-InstallerOutput
    if ($script:askPassPath) { Remove-Item -LiteralPath $script:askPassPath -ErrorAction SilentlyContinue }
    $form.Dispose()
}
