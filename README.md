# HUD Plus for BMW F15

HUD Plus adds selectable windshield HUD styles to the factory BMW F15 on NBT Evo. Open **My Vehicle → HUD Plus → HUD+ Enable**. The menu also has an **About** page and a read-only **V1.0.6** row. See the [changelog](CHANGELOG.md) for changes by version.

The **Shift Indicator** checkbox controls the top shift light. The **Shift point** menu offers 2,000–6,500 RPM in 250 RPM steps. The light builds inward starting 750 RPM below that setting, then flashes red at the centre when the engine reaches it. When **Night mode** is enabled and the car switches to night mode, the RPM numbers, gear, Comfort and Comfort+ turn orange. Eco Pro and Eco Pro+ stay light blue. Sport and Sport+ stay red.

**HUD Style** offers **Rev band** and **Minimal**. Minimal shows the live gear and drive mode beneath a full-width M-colour line. The choice is saved across restarts. The top shift light and RPM scale are part of Rev band.

Earlier builds were verified on one F15 with 286 × 150 junction surfaces. V1.0.4 shows the rev band at full brightness when it starts, and uses a taller drive-mode label in red for Sport, white for Comfort, and light blue for Eco Pro, including their Plus variants. The HUD can resume sooner after Android Auto confirms guidance has ended. Factory and Android Auto guidance retain priority. Other clusters may expose different HUD surfaces.

## Build

Install the QNX 6.5 ARM toolchain on Windows, then run from the repo root:

```powershell
.\scripts\Build-F15HudPlus.ps1
```

Use `-SdkRoot` if the SDK is outside `C:\QNX650`. The build produces `libHUDPlus.so` and `hudplus-worker.so` in `out/f15-hud-plus`. Framework stubs under `intermediate` are link-time inputs only.

## Install, update or remove

Keep the car parked with iDrive on and ENET connected. The scripts use Windows OpenSSH and ask for the head unit's SSH password. Pass `-HeadUnit` if your ENET address differs from the script default.

| Task | Command | What happens |
| --- | --- | --- |
| Fresh install | [Install-F15HudPlus.cmd](scripts/Install-F15HudPlus.cmd) | Installs HUD Plus using a free iDrive connector from 230 through 239. |
| Update HUD Plus | `.\scripts\Install-F15HudPlus.cmd -Action Update` | Retains the connector, settings, and logs and saves the previous app for `-Action RestoreUpdate`. |
| Uninstall HUD Plus | [Uninstall-F15HudPlus.cmd](scripts/Uninstall-F15HudPlus.cmd) | Moves HUD Plus out of the plugin directory. Settings and logs are saved in `/var/opt/hmi/data/ID5/HUDPlusUninstalled`. |
| Restore after uninstall | `.\scripts\Install-F15HudPlus.cmd -Action Restore` | Returns the saved HUD Plus installation to iDrive. |

Turn **HUD+ Enable** off before updating, uninstalling or restoring an installed copy. Restart iDrive after any menu change, then verify that **HUD Plus** opens before enabling it. For a worker-only test on an existing HUD Plus install, use [Install-F15HudPlusTestWorker.cmd](scripts/Install-F15HudPlusTestWorker.cmd) with the switch off. Use `-Action RestoreWorker` to roll back that test.

## Navigation and diagnostics

Factory guidance and Android Auto take priority. The rev band returns after guidance clears and the HUD is quiet. If the Android Auto route state is unavailable, HUD Plus can wait until the phone session ends.

- **HUD Plus dropouts:** Run [Get-F15HudPlusDriveLog.cmd](scripts/Get-F15HudPlusDriveLog.cmd) over ENET after the drive. Failed bitmap updates are written to iDrive's persistent log with the reply or timeout, RPM, gear, and elapsed time. No USB stick is needed.
- **Factory HUD traffic:** The [F15 Wide HUD Field Guide](docs/F15-Wide-HUD-Field-Guide.md) shows the decoded factory images and explains how to run the bundled [raw MOST capture tools](scripts/most-capture/). This capture uses a USB stick and is intended for adapting the feature to another cluster or car.

## License

See [LICENSE](LICENSE) and [NOTICE](NOTICE) for the license terms and required notices.
