# G30 HUD Plus parked test

This test targets the G30 with NBT Evo iDrive 6, 6WB, factory HUD and `NBTevo_Y21432J`. It shows HUD Plus’s M-style rev bar, gear and drive mode in the windshield. The parked test uses sample values of 3,200 RPM, Park and SPORT.

The trial opens the factory video layer by replaying NBT-AAD's synthetic guidance model on the cluster's existing guidance handle. It hides the navigation arrow, road name and distance, then posts the HUD Plus frame using its original picture header. The trial needs no route in iDrive or on a phone. It still uses the cluster's guidance service and must have that service to itself during the test.

## Build

Use the QNX 6.5 ARM SDK and separate checkouts for [BMW-iDrive6-CarPlay-HUD](https://github.com/ftojke/BMW-iDrive6-CarPlay-HUD) at `7c97af07140ea46ffa0be0f53171f42c56816b7f` and [NBT-AAD](https://github.com/Sq00ky/Supra-iDrive6-Android-Auto) at `e9da2164dae20ac0306600ee33f622084f96ceaf`.

```powershell
.\scripts\Build-G30HudTrial.ps1 -ReferenceRoot C:\path\to\BMW-iDrive6-CarPlay-HUD -NbtAadRoot C:\path\to\Supra-iDrive6-Android-Auto
```

The binary is `out/g30-hud-trial/hudplus-g30-trial`. The build folder includes the upstream PolyForm Noncommercial license and required notices. To build a Windows preview with MinGW, pass `-HostCompilerBin` pointing to the directory containing `gcc.exe` and `g++.exe`, then run:

```powershell
.\out\g30-hud-trial\hudplus-g30-preview.exe --preview 3200 P sample.ppm
```

## Check the windshield

Keep the car parked. Cancel BMW and phone guidance, disconnect CarPlay and Android Auto, and stop any other HUD add-on. Enable the factory HUD and select windshield guidance in iDrive. Connect ENET and make sure SSH is available on the head unit. Open PowerShell in the extracted ZIP folder or the test worktree and run:

```powershell
.\scripts\Test-G30HudTrial.ps1
```

Choose the displayed sample with `-DriveMode`. Supported modes are `COMFORT`, `SPORT`, `SPORT+` and `ECO PRO`.

```powershell
.\scripts\Test-G30HudTrial.ps1 -DriveMode 'ECO PRO'
```

The runner defaults to `169.254.199.119:22` and saves a timestamped log under `out/g30-hud-trial/logs`. Use `-HeadUnit` or `-Port` if your ENET SSH setup differs. It removes its temporary copy at exit and saves SSH output and any available HUD log if a run fails.

To run it manually, transfer the binary to `/dev/shmem/hudplus-g30-trial` on the NBT Evo `hu-omap` node.

```sh
chmod 755 /dev/shmem/hudplus-g30-trial
/dev/shmem/hudplus-g30-trial --parked-no-route 3200 P SPORT
cat /dev/shmem/hudplus-g30-trial.log
```

Look for the partly filled rev bar, a large **P**, and the drive mode beside **P** during the 25-second run. The G30 trial uses the existing F30 full layout, which shares its artwork with the F15. Save the PowerShell log and note what appeared and whether the overlay cleared. The trial posts transparent frames while the HUD sink is still connected, then detaches the video resource, cancels its synthetic guidance and releases its screen and network resources. If cleanup cannot be confirmed, the overlay stays visible or the process is forcibly killed, reboot the head unit to clear the temporary state.
