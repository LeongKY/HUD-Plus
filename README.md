# HUD Plus

**Rev band and Minimal styles for the factory BMW windshield HUD on NBT Evo ID6.**

[Compatibility](#compatibility) · [Build](#build) · [Install](#install-update-or-remove) · [Diagnostics](#navigation-and-diagnostics) · [Credits](#credits) · [Changelog](CHANGELOG.md) · [Disclaimer](docs/DISCLAIMER.md)

## HUD styles

| Rev band | Minimal |
| --- | --- |
| ![Rev band style thumbnail showing the scale, gear 3 and Sport](plugin/images/55001.png) | ![Minimal style thumbnail showing the M-colour line, gear 3 and Sport](plugin/images/55002.png) |
| Live RPM scale, gear, drive mode, and an optional shift indicator. | Live gear and drive mode below an M-colour line. |

Open **My Vehicle → HUD Plus → HUD+ Enable**, then choose a style under **HUD Style**. iDrive saves the selection across restarts.

- **Shift Indicator** controls the top shift light in Rev band. Choose a shift point from **2,000 to 6,500 RPM** in 250 RPM steps. The segments build inward starting 750 RPM below the selected point, then the centre flashes red when the engine reaches it.
- **Night mode** follows the car’s day/night setting. At night, the RPM labels, gear, Comfort and Comfort+ turn orange. Eco Pro and Eco Pro+ stay light blue, and Sport and Sport+ stay red.

## Compatibility

Check the tested model years and trims before choosing a worker. [Car compatibility list](docs/COMPATIBILITY.md)

## Build

Install the QNX 6.5 ARM toolchain on Windows, then run the command for your car from the repo root.

```powershell
.\scripts\Build-F15HudPlus.ps1
.\scripts\Build-F15HudPlus.ps1 -F30HudPlus
```

The first command builds the F15 into `out/f15-hud-plus`. The second builds the F30 into `out/f30-hud-plus`. Each produces `libHUDPlus.so` and `hudplus-worker.so`. Use `-SdkRoot` if the SDK is outside `C:\QNX650`. Framework stubs under `intermediate` are link-time inputs only.

## Install, update or remove

> **Disclaimer.** Use HUD Plus at your own risk. Install, configure, update, and test it only while parked. HUD Plus comes without warranty. To the extent permitted by law, contributors are not liable for vehicle or software damage. [Full disclaimer](docs/DISCLAIMER.md)

Keep the car parked with iDrive on and ENET connected. The scripts use Windows OpenSSH and ask for the head unit's SSH password. Pass `-HeadUnit` if your ENET address differs from the script default.

| Task | Command | What happens |
| --- | --- | --- |
| Fresh install | [F15 installer](scripts/Install-F15HudPlus.cmd) or [F30 installer](scripts/Install-F30HudPlus.cmd) | Installs HUD Plus using a free iDrive connector from 230 through 239. |
| Update HUD Plus | Run the matching installer with `-Action Update` | Retains the connector, settings, and logs and saves the previous app for `-Action RestoreUpdate`. |
| Uninstall HUD Plus | Run the matching installer with `-Action Uninstall` | Moves HUD Plus out of the plugin directory. Settings and logs are saved in `/var/opt/hmi/data/ID5/HUDPlusUninstalled`. |
| Restore after uninstall | Run the matching installer with `-Action Restore` | Returns the saved HUD Plus installation to iDrive. |

Turn **HUD+ Enable** off before updating, uninstalling or restoring an installed copy. Restart iDrive after any menu change, then verify that **HUD Plus** opens before enabling it. For a worker-only test, run the matching installer with `-Action TestWorker`. Pass `-TestWorkerPath` to select a separate test build and use `-Action RestoreWorker` to roll it back.

## Navigation and diagnostics

Factory guidance and Android Auto take priority. The rev band returns after guidance clears and the HUD is quiet. If the Android Auto route state is unavailable, HUD Plus can wait until the phone session ends.

- **HUD Plus dropouts.** Run [Get-F15HudPlusDriveLog.cmd](scripts/Get-F15HudPlusDriveLog.cmd) over ENET after the drive. Pass `-Vehicle F30` for an F30 log filename. Failed bitmap updates are written to iDrive's persistent log with the reply or timeout, RPM, gear, and elapsed time. No USB stick is needed.
- **Factory HUD traffic.** To adapt the layouts to another cluster, use the USB capture and analysis workflow. [F15 wide HUD field guide](docs/F15-Wide-HUD-Field-Guide.md) · [Raw MOST capture tools](scripts/most-capture/)

## Credits

- **NBT AA** and its contributors for the iDrive app and car-data subscription work used by the plugin, and for the HUDTerminal notes. [Sq00ky/Supra-iDrive6-Android-Auto](https://github.com/Sq00ky/Supra-iDrive6-Android-Auto)
- **NBT Evo HUD Sport** and its contributors for the rev band work and F-series HUD experiments. [ronpyvn/nbtevo-hud-sport](https://github.com/ronpyvn/nbtevo-hud-sport)
- **iDriveDeck** and its contributors for their work on native BMW iDrive gauges and diagnostics. [inotbarnacle/iDriveDeck](https://github.com/inotbarnacle/iDriveDeck)

## License

The HUD worker, renderers, and deployment scripts use the MIT License. The iDrive menu plugin and the compiled `libHUDPlus.so` use PolyForm Noncommercial 1.0.0. [MIT terms](LICENSE) · [Plugin license](LICENSES/PolyForm-Noncommercial-1.0.0.txt) · [Upstream notices](NOTICE)

## Support HUD Plus

If you’d like to support the project, you can make an optional donation. [Buy LeongKY a coffee](https://buymeacoffee.com/leongky)
