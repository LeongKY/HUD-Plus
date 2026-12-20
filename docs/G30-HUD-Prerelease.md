# HUD Plus G30 1.0.7-g30.1

This noncommercial prerelease is for a parked BMW G30 with NBT Evo iDrive 6, 6WB, the factory windshield HUD, and head-unit software `NBTevo_Y21432J`. It shows the existing full HUD Plus layout with a sample 3,200 RPM, **P**, and **SPORT** beside the gear. Start each 25-second test manually. The prerelease displays sample values and requires a separate test run after each head-unit startup.

## Install and test

1. Extract the ZIP on a Windows PC with OpenSSH Client. Connect to the car over ENET with SSH access to the `hu-omap` head-unit node.
2. Park the car, enable the factory HUD, and select windshield guidance in iDrive. Cancel iDrive and phone routes, disconnect CarPlay and Android Auto, and stop any other HUD overlay.
3. Open `scripts\HUD-Plus-G30-Prerelease.cmd` and choose **I** to install or update. The installer stages the executable and then replaces the previous prerelease at `/var/opt/hmi/data/ID5/HUDPlus-G30-Prerelease`.
4. Open the launcher again and choose **R**. Look for the rev bar, **P**, and **SPORT**. The trial briefly opens the cluster video layer with synthetic guidance while iDrive and phone navigation stay idle.
5. Send the run log from `out\g30-hud-trial\logs` along with your model, head-unit version, whether the overlay appeared, and whether it cleared. If the overlay remains visible or cleanup fails, reboot the head unit while parked.

The launcher uses `169.254.199.119:22`. Use PowerShell if your address or port differs, or to choose a sample mode. Modes are `COMFORT`, `SPORT`, `SPORT+`, and `ECO PRO`.

```powershell
.\scripts\Test-G30HudTrial.ps1 -Action RunInstalled -DriveMode 'ECO PRO'
```

Choose **U** to remove the prerelease executable from the head unit. The Windows logs stay in the extracted folder.

## Verification

The final layout appeared in HMIEmu on the third parked trial. The first two passes showed factory speed only. Cleanup could not be confirmed after the visual pass. Installation and display on a physical G30 are pending.
