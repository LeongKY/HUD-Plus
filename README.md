# HUD Plus for BMW F15 and F30

HUD Plus adds selectable styles to the factory windshield HUD on verified BMW F15 and F30 setups with NBT Evo. Open **My Vehicle → HUD Plus → HUD+ Enable**. The menu also has an **About** page and a read-only **V1.0.6** row. See the [car compatibility list](docs/COMPATIBILITY.md) and [changelog](CHANGELOG.md).

The **Shift Indicator** checkbox controls the top shift light. The **Shift point** menu offers 2,000–6,500 RPM in 250 RPM steps. The light builds inward starting 750 RPM below that setting, then flashes red at the centre when the engine reaches it. When **Night mode** is enabled and the car switches to night mode, the RPM numbers, gear, Comfort and Comfort+ turn orange. Eco Pro and Eco Pro+ stay light blue. Sport and Sport+ stay red.

**HUD Style** offers **Rev band** and **Minimal**. Minimal shows the live gear and drive mode beneath a full-width M-colour line. The choice is saved across restarts. The top shift light and RPM scale are part of Rev band.

The F15 and F30 use different HUD surfaces. Choose the matching build and installer for your car. Factory and Android Auto guidance retain priority.

## Build

Install the QNX 6.5 ARM toolchain on Windows, then run the command for your car from the repo root.

```powershell
.\scripts\Build-F15HudPlus.ps1
.\scripts\Build-F15HudPlus.ps1 -F30HudPlus
```

The first command builds the F15 into `out/f15-hud-plus`. The second builds the F30 into `out/f30-hud-plus`. Each produces `libHUDPlus.so` and `hudplus-worker.so`. Use `-SdkRoot` if the SDK is outside `C:\QNX650`. Framework stubs under `intermediate` are link-time inputs only.

## Install, update or remove

Keep the car parked with iDrive on and ENET connected. The scripts use Windows OpenSSH and ask for the head unit's SSH password. Pass `-HeadUnit` if your ENET address differs from the script default.

| Task | Command | What happens |
| --- | --- | --- |
| Fresh install | [F15 installer](scripts/Install-F15HudPlus.cmd) or [F30 installer](scripts/Install-F30HudPlus.cmd) | Installs HUD Plus using a free iDrive connector from 230 through 239. |
| Update HUD Plus | Run the matching installer with `-Action Update` | Retains the connector, settings, and logs and saves the previous app for `-Action RestoreUpdate`. |
| Uninstall HUD Plus | Run the matching installer with `-Action Uninstall` | Moves HUD Plus out of the plugin directory. Settings and logs are saved in `/var/opt/hmi/data/ID5/HUDPlusUninstalled`. |
| Restore after uninstall | Run the matching installer with `-Action Restore` | Returns the saved HUD Plus installation to iDrive. |
| Replace ShiftLight on F30 | `.\scripts\Install-F30HudPlus.cmd -Action ReplaceShiftLight` | Turn ShiftLight off first. The installer saves it so `-Action RestoreShiftLight` can restore it. |

Turn **HUD+ Enable** off before updating, uninstalling or restoring an installed copy. Restart iDrive after any menu change, then verify that **HUD Plus** opens before enabling it. For a worker-only test, run the matching installer with `-Action TestWorker`. Pass `-TestWorkerPath` to select a separate test build and use `-Action RestoreWorker` to roll it back.

## Navigation and diagnostics

Factory guidance and Android Auto take priority. The rev band returns after guidance clears and the HUD is quiet. If the Android Auto route state is unavailable, HUD Plus can wait until the phone session ends.

- **HUD Plus dropouts.** Run [Get-F15HudPlusDriveLog.cmd](scripts/Get-F15HudPlusDriveLog.cmd) over ENET after the drive. Pass `-Vehicle F30` for an F30 log filename. Failed bitmap updates are written to iDrive's persistent log with the reply or timeout, RPM, gear, and elapsed time. No USB stick is needed.
- **Factory HUD traffic:** The [F15 Wide HUD Field Guide](docs/F15-Wide-HUD-Field-Guide.md) shows the decoded factory images and explains how to run the bundled [raw MOST capture tools](scripts/most-capture/). This capture uses a USB stick and is intended for adapting the feature to another cluster or car.

## License

See [LICENSE](LICENSE) and [NOTICE](NOTICE) for the license terms and required notices.
