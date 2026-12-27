# HUD Plus G30 1.0.7-g30.5

This installer hotfix supports head units that lack the `rmdir` command. The HUD worker and iDrive plugin are the same binaries as in `1.0.7-g30.3`.

This noncommercial prerelease targets the BMW G30 with NBT Evo iDrive 6, 6WB, the factory windshield HUD, and head-unit software `NBTevo_Y21432J`. The existing full HUD Plus layout shows RPM, gear, and drive mode from iDrive's Car Data Service. The worker starts with iDrive and waits for valid vehicle data and confirmed idle navigation. It releases the HUD when navigation takes over and resumes after navigation has been idle for three seconds.

## Install and test

1. Extract the ZIP on a Windows PC with OpenSSH Client. Connect to the car over ENET with SSH access to the `hu-omap` head-unit node.
2. Park the car, enable the factory HUD, and select windshield guidance in iDrive. Cancel iDrive and phone routes, disconnect CarPlay and Android Auto, and stop any other HUD overlay.
3. Open `scripts\HUD-Plus-G30-Prerelease.cmd` and choose **I**. The installer puts the worker and the vehicle-data plugin in `/var/opt/hmi/data/ID5/Plugins/HUDPlusG30`. Restart iDrive while parked. On a new installation, **HUD Plus Enable** is on in the iDrive **HUD Plus G30** menu.
4. With navigation idle, check that the RPM bar follows the tachometer and the mode label follows iDrive. In Park, the gear should be **P**. The worker opens the cluster video layer with synthetic guidance while iDrive and phone navigation stay idle.
5. Choose **R** in the Windows launcher to collect status and logs. Send the log from `out\g30-hud-trial\logs` along with your model, head-unit version, and whether the overlay appeared and cleared. If the overlay remains visible or cleanup fails, restart iDrive while parked.

The launcher uses `169.254.199.119:22`. Use PowerShell if your address or port differs. For a fixed test frame, turn off **HUD Plus Enable** first, then use the temporary upload action.

```powershell
.\scripts\Test-G30HudTrial.ps1 -Action UploadRun -DriveMode 'ECO PRO'
```

Choose **U** to remove the live prerelease from the head unit, then restart iDrive to unload the data plugin. Windows logs stay in the extracted folder.

## Recover from exit code 3 after installing g30.3

If the install log says the HUD was installed and reports that `rmdir` could not execute, the old installer may have left its operation lock. Use **R** in this package to save status and head-unit logs before restarting or uninstalling.

Close any other HUD Plus launcher or install session. In the updated launcher, choose **I** to update directly or **U** to uninstall. If it offers to recover the lock, choose **Y** to retry that action. The HUD worker and plugin already installed by g30.3 can be updated in place.

The recovery option removes an empty legacy lock and refuses recovery if the folder contains files or a maintenance pause is active. Restart iDrive after the action completes.

## Verification

HMIEmu tests the G30 cluster and HUD. The host test adapter feeds simulated Car Data Service snapshots into the same reader and startup gate the QNX worker uses. Automatic startup through the iDrive plugin and live signals on a physical G30 are pending.
