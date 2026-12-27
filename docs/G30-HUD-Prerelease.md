# HUD Plus G30 1.1.0

Choose **G30** in the universal Windows installer for installation, updates, status and logs, or removal. The separate G30 launcher is also included for installer recovery from earlier G30 builds.

This noncommercial prerelease targets the BMW G30 with NBT Evo iDrive 6, 6WB, the factory windshield HUD, and head-unit software `NBTevo_Y21432J`. The existing full HUD Plus layout shows RPM, gear, and drive mode from iDrive's Car Data Service. The worker starts with iDrive and waits for valid vehicle data and confirmed idle navigation. It releases the HUD when navigation takes over and resumes after navigation has been idle for three seconds.

## Install and test

1. Extract the ZIP on a Windows PC with OpenSSH Client. Connect to the car over ENET with SSH access to the `hu-omap` head-unit node.
2. Park the car, enable the factory HUD, and select windshield guidance in iDrive. Cancel iDrive and phone routes, disconnect CarPlay and Android Auto, and stop any other HUD overlay.
3. Open `Install-HudPlus.cmd`, select **G30**, and click **Install**. The installer puts the worker and vehicle-data plugin in `/var/opt/hmi/data/ID5/Plugins/HUDPlusG30`. Restart iDrive while parked. On a new installation, **HUD+ Enable** is on in the iDrive **HUD Plus G30** menu.
4. With navigation idle, check that the RPM bar follows the tachometer and the mode label follows iDrive. In Park, the gear should be **P**. The worker opens the cluster video layer with synthetic guidance while iDrive and phone navigation stay idle.
5. Choose **Get logs** for G30. Send the log from `out\g30-hud-trial\logs` along with your model, head-unit version, and whether the overlay appeared and cleared. If the overlay remains visible or cleanup fails, restart iDrive while parked.

The G30 menu offers **Rev band**, **Minimal**, **Rev bar range**, **Shift Indicator**, **Shift point**, **Night mode**, and **Only in SPORT and SPORT+**. The shift indicator appears in Rev band. Night colors follow iDrive's day/night signal when Night mode is enabled. Updates preserve G30 settings and the existing HUD enable state.

The G30 profile defaults to `169.254.199.119:22`. For a fixed test frame, turn off **HUD+ Enable** first, then use the temporary upload action.

```powershell
.\scripts\Test-G30HudTrial.ps1 -Action UploadRun -DriveMode 'ECO PRO'
```

Choose **Uninstall** with G30 selected, then restart iDrive to unload the data plugin. Windows logs stay in the extracted folder.

## Recover from exit code 3 after installing g30.3

If the install log says the HUD was installed and reports that `rmdir` could not execute, the old installer may have left its operation lock. Use **Get logs** to save status and head-unit logs before restarting or uninstalling.

Close any other HUD Plus launcher or install session. If the Windows installer offers to recover the lock, confirm, re-enter the SSH password, and click the same action again. The separate `scripts\HUD-Plus-G30-Prerelease.cmd` launcher also offers recovery when you choose **I** or **U**.

The recovery option removes an empty legacy lock and refuses recovery if the folder contains files or a maintenance pause is active. Restart iDrive after the action completes.

## Verification

Testers reported successful installation of the G30 test build. The host adapter exercises the release settings and startup gate with simulated Car Data Service values. The new settings still need individual confirmation on a physical G30.
