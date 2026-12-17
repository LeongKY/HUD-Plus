# Troubleshoot HUD Plus

Use the drive log when HUD Plus never appears, the rev bar freezes, or the overlay disappears and comes back. Note the approximate time of the issue and your time zone so you can find the matching entries later.

## Collect the drive log

1. Park the car. Keep iDrive on and connect your Windows PC to the head unit with the ENET cable. If possible, collect the log before restarting iDrive so the current session’s logs are still available.
2. Open `Install-HudPlus.cmd`, enter the head unit’s SSH password in the window, and click **Get logs**. The standalone collector is also available in `scripts` for older packages. [Drive log collector](../scripts/Get-F15HudPlusDriveLog.cmd)
3. The installer window shows `=== Complete ===` when collection finishes. Look in the HUD Plus folder for `HUD-Plus-drive-diagnostic-YYYYMMDD-HHMMSS.log` from the GUI or `F15-HUD-Plus-drive-diagnostic-YYYYMMDD-HHMMSS.log` from the standalone collector.

For an **F30** log filename, open PowerShell in the HUD Plus folder and run the command below. The profile prefix only affects the filename.

```powershell
.\scripts\Get-F15HudPlusDriveLog.cmd -Vehicle F30
```

The default head unit address is `169.254.199.99`. If yours differs, use `-HeadUnit` followed by your address. You can combine it with `-Vehicle F30`.

If Windows reports `unsupported option "accept-new"`, the installer found an outdated `ssh.exe`. Enable or update the Windows OpenSSH Client, then reopen the installer. The installer window uses OpenSSH 8.5 or newer. [Windows OpenSSH installation instructions](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse)

If the log is empty or ends before `=== Complete ===`, check the installer’s output for an SSH error. If `ssh.exe` is missing, enable the Windows OpenSSH Client. For a timeout or refused connection, check that iDrive is on, the ENET cable is connected, the address is correct, and SSH is enabled on the head unit. `No HUD Plus installation or uninstall backup found` means the collector could not find a HUD Plus manifest in either location it checks.

## Find the failure

Search for entries around the time you noted. The persistent drive events use **UTC** and are listed oldest first. The filename uses the Windows PC’s local time at collection. The current-session worker log at the bottom uses seconds since the head unit booted.

| What you see | What to check |
| --- | --- |
| The **HUD Plus** menu is missing from **My Vehicle** | Check the installer output and restart iDrive after a successful install. While parked, run `.\scripts\Install-HudPlus.cmd -Action Verify` from the HUD Plus folder to check the installed files and recent worker output. |
| The menu opens, but the overlay never appears | Check that the factory windshield HUD and **HUD+ Enable** are on. If **Only in SPORT and SPORT+** is enabled, HUD Plus can be hidden in Comfort. End active navigation while parked and check again. |
| `no HUDTerminal 82/00 in the registry` | The worker could not find the factory HUD service during that attempt. Check that the factory HUD works and include this line in your report. |
| `expected 286 x 150` or `requires 250 x 116` | The cluster did not report the surface size the selected profile expects. Look for `F15 service started` or `F30 service started` and compare the selected profile and car with the compatibility list. |
| `hidden for CarPlay` or `waiting for a quiet HUD before resuming` | HUD Plus can yield to active guidance or another HUD client. Check whether the overlay returns after guidance ends. |
| `C05 ... failed`, `ErrorAck`, or `timeout` | A bitmap update failed. Look at the next entries for a recovery, a frame rebuild, or repeated failures. A `recovered by swapping handle` or `restored live Rev band RPM artwork` entry on the same worker PID points to a recovered display dropout. |
| A new `iDrive start` marker or a different worker PID | Check whether the iDrive screen also restarted and whether the previous worker logged `service stopped`. The marker or PID change alone cannot tell you what triggered the restart. |

The F30 profile is the fallback when the universal installer cannot identify the HUD. If the log suggests a profile mismatch, save the log and check compatibility before changing the installation. [Tested cars](COMPATIBILITY.md)

## Share the useful details

Include the HUD Plus version, BMW model and year, NBT Evo software version if known, and the installed F15 or F30 profile. Note the local time and time zone, the HUD style and drive mode, whether navigation was active, and whether only the overlay disappeared or the whole iDrive screen restarted.

Attach the drive log, or paste the relevant entries with a few lines before and after the failure. Remove any personal or location details before posting publicly. Keep the timestamps, error text, and worker PID so the event can be traced. If the menu never appeared after installation, include the installer or `Verify` output as well.
