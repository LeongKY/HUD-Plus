# HUD Plus for BMW F15

HUD Plus displays a full-width rev band, gear and driving mode on the factory F15 HUD via NBT Evo. The iDrive menu is **My Vehicle → HUD Plus → HUD+ Enable**.

Factory navigation and Android Auto take priority. In the parked test, Android Auto showed its arrow about five seconds after HUD Plus cleared, and the rev band returned after the route ended with the phone still connected. If the Android Auto guidance log is unavailable, HUD Plus waits for the Android Auto session to end.

See the [F15 Wide HUD Field Guide](docs/F15-Wide-HUD-Field-Guide.md) for the decoded factory junction images, instructions for the bundled MOST capture tools, and the full-width drawing sequence.

## Build and test

On Windows with the QNX 6.5 SDK installed, run:

```powershell
.\Build-F15HudPlus.ps1
```

Use `-SdkRoot` if the SDK is outside `C:\QNX650`.

While parked with ENET connected, run `Install-F15HudPlus.cmd` and restart iDrive. This is a fresh installation. The installer stops if another iDrive app already uses connector 230. Enable HUD Plus from My Vehicle after verifying the menu, or leave the switch off and run `Test-F15HudPlus.ps1 -ReplacePreview` for a temporary worker test.

To remove HUD Plus, untick **HUD+ Enable** while parked, run `Uninstall-F15HudPlus.cmd`, then restart iDrive. The script moves the app outside the plugin folder and saves its settings and logs at `/var/opt/hmi/data/ID5/HUDPlusUninstalled`. Run `Install-F15HudPlus.ps1 -Action Restore` to restore that backup, then restart iDrive.

## v1.0.1 diagnostic worker

On an existing HUD Plus installation, `Install-F15HudPlus.ps1 -Action TestWorker` swaps only the worker and saves its predecessor. Turn **HUD+ Enable** off before the swap or before `-Action RestoreWorker`, then turn it back on to start the worker.

At startup, HUD Plus reads the existing Android Auto RAM log for the latest route status, even if the status is older than the last 64 KB. It then reads new entries as they arrive.

The worker records C05 upload failures in iDrive's persistent event log. Each record includes the cluster reply or timeout, RPM, gear, previous displayed RPM and gear, bitmap size, and elapsed time. No USB stick is required. After the drive, reconnect ENET while parked and run `Get-F15HudPlusDriveLog.cmd` to save the log on the laptop.

## V1.0.2 menu and startup

The last two menu rows are **About** and the read-only **V1.0.2** label. The worker uses a one-second quiet period on first startup when navigation is idle. The longer wait remains in effect after active navigation, other HUD traffic, or a failed draw.

To upgrade an existing installation, build the plugin and worker, park with **HUD+ Enable** off, then run `Install-F15HudPlus.ps1 -Action Update` and restart iDrive. The update retains settings and event logs and keeps the previous app for `-Action RestoreUpdate`.

## License

See [LICENSE](LICENSE) and [NOTICE](NOTICE) for the license terms and required notices.
