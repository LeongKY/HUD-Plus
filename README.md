# HUD Plus

**Rev band and Minimal styles for the factory BMW windshield HUD on NBT Evo ID6.**

**[Download HUD Plus v1.0.6 for Windows](https://github.com/LeongKY/HUD-Plus/releases/download/v1.0.6/HUD-Plus-v1.0.6-Windows.zip)** · Includes both prebuilt HUD profiles and the universal installer.

| Rev band | Minimal |
| --- | --- |
| ![Rev band style thumbnail showing the scale, gear 3 and Sport](plugin/images/55001.png) | ![Minimal style thumbnail showing the M-colour line, gear 3 and Sport](plugin/images/55002.png) |
| Live RPM scale, gear, drive mode, and an optional shift indicator. | Live gear and drive mode below an M-colour line. |

[Install](#install) · [Update or remove](#update-or-remove) · [Compatibility](#compatibility) · [Build from source](#build-from-source) · [Diagnostics](#navigation-and-diagnostics) · [Credits](#credits) · [Changelog](CHANGELOG.md) · [Disclaimer](docs/DISCLAIMER.md)

## Install

> **Disclaimer.** Use HUD Plus at your own risk. Install, configure, update, and test it only while parked. HUD Plus comes without warranty. To the extent permitted by law, contributors are not liable for vehicle or software damage. [Full disclaimer](docs/DISCLAIMER.md)

You’ll need a BMW with **NBT Evo ID6 and a factory windshield HUD**, a Windows PC with the **OpenSSH Client**, an **ENET cable**, and the **head unit’s SSH password**. Check the tested cars before starting. [Compatibility list](docs/COMPATIBILITY.md)

1. **Prepare the installer.** Extract the entire prebuilt ZIP. It includes both profiles. If you’re using a source checkout, [build both profiles](#build-from-source) first.
2. **Connect to the car.** Park, switch iDrive on, and connect the Windows PC to the car with the ENET cable.
3. **Run the installer.** Double-click `Install-HudPlus.cmd` in the extracted folder. In a source checkout, open the `scripts` folder to find it. Enter the head unit’s SSH password when prompted. The installer checks the factory HUD surface sizes and uses **F30** if it can’t identify the profile. The console shows the selected profile and whether the install succeeded. [Universal installer](scripts/Install-HudPlus.cmd)
4. **Restart iDrive and enable HUD Plus.** After the installer reports success, hold the iDrive volume knob until the screen goes dark. After iDrive restarts, open **My Vehicle → HUD Plus**, turn on **HUD+ Enable**, and choose **Rev band** or **Minimal** under **HUD Style**.

### Manual profile or ENET address

Run these commands from the HUD Plus folder in PowerShell. Use `-Vehicle F15` to force the F15 profile, or `-Vehicle F30` to force F30. The `scripts` folder also contains separate launchers. [F15 launcher](scripts/Install-F15HudPlus.cmd) · [F30 launcher](scripts/Install-F30HudPlus.cmd)

```powershell
.\scripts\Install-HudPlus.cmd -Vehicle F15
```

The default head unit address is `169.254.199.99`. If your car uses a different address, replace the example below with your head unit’s address.

```powershell
.\scripts\Install-HudPlus.cmd -HeadUnit 169.254.1.10
```

If `ssh.exe` is missing, enable the Windows OpenSSH Client. If SSH times out or reports a refused connection, check the ENET cable, confirm iDrive is on and SSH is enabled on the head unit, and verify the address.

## Update or remove

For an update, use an updated prebuilt package or [rebuild both profiles](#build-from-source) from the updated source. With the car parked, turn off **My Vehicle → HUD Plus → HUD+ Enable** before changing an existing installation. Run the command from the HUD Plus folder in PowerShell, then restart iDrive as you would after a fresh install.

| Task | Command | What happens |
| --- | --- | --- |
| Update | `.\scripts\Install-HudPlus.cmd -Action Update` | Keeps the installed profile, iDrive connector, settings, and logs. Saves the previous version for rollback. |
| Roll back an update | `.\scripts\Install-HudPlus.cmd -Action RestoreUpdate` | Restores the version saved by the last update. |
| Uninstall | `.\scripts\Install-HudPlus.cmd -Action Uninstall` | Removes the HUD Plus menu and saves the app, settings, and logs on the head unit. |
| Restore after uninstall | `.\scripts\Install-HudPlus.cmd -Action Restore` | Returns the saved HUD Plus installation to iDrive. |

If the updater can’t identify an older installation, rerun the update with its existing profile, for example `.\scripts\Install-HudPlus.cmd -Action Update -Vehicle F15`.

## HUD styles

Open **My Vehicle → HUD Plus → HUD+ Enable**, then choose a style under **HUD Style**. iDrive saves the selection across restarts.

- **Shift Indicator** controls the top shift light in Rev band. Choose a shift point from **2,000 to 6,500 RPM** in 250 RPM steps. The segments build inward starting 750 RPM below the selected point, then the centre flashes red when the engine reaches it.
- **Night mode** follows the car’s day/night setting. At night, the RPM labels, gear, Comfort and Comfort+ turn orange. Eco Pro and Eco Pro+ stay light blue, and Sport and Sport+ stay red.

## Compatibility

Check the tested model years and trims. The F30 profile is the fallback for an unrecognized HUD, and compatibility on other BMWs varies by cluster and firmware. [Car compatibility list](docs/COMPATIBILITY.md)

## Build from source

Install the QNX 6.5 ARM toolchain on Windows. Open PowerShell in the HUD Plus source checkout and run both commands to prepare the universal installer.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Build-F15HudPlus.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Build-F15HudPlus.ps1 -F30HudPlus
```

Each build creates `libHUDPlus.so` and `hudplus-worker.so` in its profile folder, `out/f15-hud-plus` or `out/f30-hud-plus`. If your SDK is outside `C:\QNX650`, add `-SdkRoot` followed by its path to both commands. Keep the output folders in place, then [run the installer](#install).

## Navigation and diagnostics

Factory guidance and Android Auto take priority. The rev band returns after guidance clears and the HUD is quiet. If the Android Auto route state is unavailable, HUD Plus can wait until the phone session ends.

- **HUD Plus dropouts.** Run [Get-F15HudPlusDriveLog.cmd](scripts/Get-F15HudPlusDriveLog.cmd) over ENET after the drive. Pass `-Vehicle F30` for an F30 log filename. Failed bitmap updates are written to iDrive's persistent log with the reply or timeout, RPM, gear, and elapsed time. No USB stick is needed.
- **Worker-only testing.** Turn off **HUD+ Enable** before running the installer with `-Action TestWorker`. Pass `-Vehicle F15`, `-Vehicle F30`, or `-TestWorkerPath` pointing to a separate build. Use `-Action RestoreWorker` to roll it back.
- **Factory HUD traffic.** To adapt the layouts to another cluster, use the USB capture and analysis workflow. [F15 wide HUD field guide](docs/F15-Wide-HUD-Field-Guide.md) · [Raw MOST capture tools](scripts/most-capture/)

## Credits

- **NBT AA** and its contributors for the iDrive app and car-data subscription work used by the plugin, and for the HUDTerminal notes. [Sq00ky/Supra-iDrive6-Android-Auto](https://github.com/Sq00ky/Supra-iDrive6-Android-Auto)
- **NBT Evo HUD Sport** and its contributors for the rev band work and F-series HUD experiments. [ronpyvn/nbtevo-hud-sport](https://github.com/ronpyvn/nbtevo-hud-sport)
- **iDriveDeck** and its contributors for their work on native BMW iDrive gauges and diagnostics. [inotbarnacle/iDriveDeck](https://github.com/inotbarnacle/iDriveDeck)

## License

The HUD worker, renderers, and deployment scripts use the MIT License. The iDrive menu plugin and the compiled `libHUDPlus.so` use PolyForm Noncommercial 1.0.0. [MIT terms](LICENSE) · [Plugin license](LICENSES/PolyForm-Noncommercial-1.0.0.txt) · [Upstream notices](NOTICE)

## Support HUD Plus

If you’d like to support the project, you can make an optional donation. [Buy LeongKY a coffee](https://buymeacoffee.com/leongky)
