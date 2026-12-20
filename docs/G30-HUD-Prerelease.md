# HUD Plus G30 1.0.7-g30.2

This noncommercial prerelease is for a parked BMW G30 with NBT Evo iDrive 6, 6WB, the factory windshield HUD, and head-unit software `NBTevo_Y21432J`. The existing full HUD Plus layout shows RPM, gear, and drive mode as reported by iDrive's Car Data Service. Start each 25-second test manually. The live test requires all three values and stops if the data disappears.

## Install and test

1. Extract the ZIP on a Windows PC with OpenSSH Client. Connect to the car over ENET with SSH access to the `hu-omap` head-unit node.
2. Park the car, enable the factory HUD, and select windshield guidance in iDrive. Cancel iDrive and phone routes, disconnect CarPlay and Android Auto, and stop any other HUD overlay.
3. Open `scripts\HUD-Plus-G30-Prerelease.cmd` and choose **I**. The installer puts the worker and the vehicle-data plugin in `/var/opt/hmi/data/ID5/Plugins/HUDPlusG30`. Restart iDrive while parked to load the plugin.
4. Open the launcher again and choose **R**. Check that the RPM bar follows the tachometer and the mode label follows iDrive. In Park, the gear should be **P**. The trial briefly opens the cluster video layer with synthetic guidance while iDrive and phone navigation stay idle.
5. Send the run log from `out\g30-hud-trial\logs` along with your model, head-unit version, whether the overlay appeared, and whether it cleared. If the overlay remains visible or cleanup fails, reboot the head unit while parked.

The launcher uses `169.254.199.119:22`. Use PowerShell if your address or port differs. To diagnose the display separately with a fixed test frame, use the temporary upload action.

```powershell
.\scripts\Test-G30HudTrial.ps1 -Action UploadRun -DriveMode 'ECO PRO'
```

Choose **U** to remove the live prerelease from the head unit, then restart iDrive to unload the data plugin. Windows logs stay in the extracted folder.

## Verification

HMIEmu tests the G30 cluster and HUD. The host test adapter feeds simulated Car Data Service snapshots into the same reader the QNX trial uses. Loading the plugin and receiving live values on a physical G30 are pending.
