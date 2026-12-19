# HUD Plus

**Rev band and Minimal styles for the factory BMW windshield HUD on NBT Evo ID6.**

**[Download HUD Plus v1.0.9 for Windows](https://github.com/LeongKY/HUD-Plus/releases/download/v1.0.9/HUD-Plus-v1.0.9-Windows.zip)** · Includes both prebuilt HUD profiles and the Windows installer.

| Rev band | Minimal |
| --- | --- |
| ![Rev band style thumbnail showing the scale, gear 3 and Sport](plugin/images/55001.png) | ![Minimal style thumbnail showing the M-colour line, gear 3 and Sport](plugin/images/55002.png) |
| Live RPM scale, gear, drive mode, and an optional shift indicator. | Live gear and drive mode below an M-colour line. |

[Install](#install) · [Update or remove](#update-or-remove) · [Compatibility](#compatibility) · [Build from source](#build-from-source) · [Diagnostics](#navigation-and-diagnostics) · [Credits](#credits) · [Changelog](CHANGELOG.md) · [Disclaimer](docs/DISCLAIMER.md)

## Install

![HUD Plus v1.0.7 installer window showing Install, Update, Uninstall, and Get logs](docs/images/hud-plus-v1.0.7-installer.png)

> **Disclaimer.** Use HUD Plus at your own risk. Install, configure, update, and test it only while parked. HUD Plus comes without warranty. To the extent permitted by law, contributors are not liable for vehicle or software damage. [Full disclaimer](docs/DISCLAIMER.md)

You’ll need a BMW with **NBT Evo ID6 and a factory windshield HUD**, a Windows PC with the **OpenSSH Client**, an **ENET cable**, and the **head unit’s SSH password**. Check the tested cars before starting. [Compatibility list](docs/COMPATIBILITY.md)

1. **Prepare the installer.** Extract the entire prebuilt ZIP. It includes both profiles. If you’re using a source checkout, [build both profiles](#build-from-source) first.
2. **Connect to the car.** Park, switch iDrive on, and connect the Windows PC to the car with the ENET cable.
3. **Run the installer.** Double-click `Install-HudPlus.cmd` in the extracted folder. In a source checkout, open the `scripts` folder to find it. Enter the head unit’s SSH password in the installer window and click **Install**. Progress and the selected HUD profile appear in the window, followed by a **Done** dialog. Automatic selection uses **F30** if the installer can’t identify the profile. [Universal installer](scripts/Install-HudPlus.cmd)
4. **Enable HUD Plus after iDrive restarts.** The installer requests a restart after a successful install. If iDrive stays on, hold the volume knob until the screen goes dark. After it restarts, open **My Vehicle → HUD Plus**, turn on **HUD+ Enable**, and choose **Rev band** or **Minimal** under **HUD Style**.

### Manual profile or ENET address

In the installer window, leave the profile on **Automatic** or choose **F15** or **F30**. The default head unit address is `169.254.199.99`. If your car uses a different address, enter it in **Head unit address**.

If `ssh.exe` is missing, enable the Windows OpenSSH Client. If SSH times out or reports a refused connection, check the ENET cable, confirm iDrive is on and SSH is enabled on the head unit, and verify the address.

## Update or remove

For an update, use an updated prebuilt package or [rebuild both profiles](#build-from-source) from the updated source. With the car parked, turn off **My Vehicle → HUD Plus → HUD+ Enable** before changing an existing installation.

Open `Install-HudPlus.cmd`, enter the head unit password, and choose an action.

- **Update** keeps the installed profile, iDrive connector, settings, and logs. It also saves the previous version for rollback. Leave the HUD profile on **Automatic** unless the installer asks you to select the profile of an older installation.
- **Uninstall** removes the HUD Plus menu and saves the app, settings, and logs on the head unit.

The installer window shows the result and requests an iDrive restart after either action succeeds.

## HUD styles

Open **My Vehicle → HUD Plus → HUD+ Enable**, then choose a style under **HUD Style**. iDrive saves the selection across restarts.

- **Rev bar range** is available in v1.0.7. Choose **4,000, 5,000, 6,000, 7,000, or 8,000 RPM** under **My Vehicle → HUD Plus → Rev bar range**. The default is **8,000 RPM**. Every range uses whole-number tick labels, the same ending line, and yellow and red end zones. The bar stays full at and above the selected maximum.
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

Factory guidance and active Android Auto guidance take priority. HUD Plus returns once guidance clears and the HUD is quiet. On F30, the overlay can stay visible while Android Auto is connected without a route. On F15, HUD Plus can wait until the phone session ends if the Android Auto route state is unavailable.

- **HUD Plus dropouts.** With ENET connected, enter the head unit password in the installer window and click **Get logs**. The window shows the result and where the log is saved. [Troubleshooting guide](docs/TROUBLESHOOTING.md)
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
