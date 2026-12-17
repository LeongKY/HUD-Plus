# G30 HUD Plus parked test

This test targets the G30 with NBT Evo iDrive 6, 6WB, factory HUD and `NBTevo_Y21432J`. It posts HUD Plus’s M-style rev bar and gear into the G30 windshield DisplaySink. Supply a sample RPM and gear so the parked test can run without changing gears or revving the engine.

The program opens the reference DisplaySink and QNX Screen Display 1. It does not register BMW guidance resources, attach a maneuver or start a route. If DisplaySink accepts frames but the windshield stays blank, this run has only shown that the screen path accepted the frame. Check the windshield in person. Either a sink setup failure or a blank display leaves route-free support unverified.

## Build

Check out commit `7c97af07140ea46ffa0be0f53171f42c56816b7f` of [BMW-iDrive6-CarPlay-HUD](https://github.com/ftojke/BMW-iDrive6-CarPlay-HUD) separately. Build with the QNX 6.5 ARM SDK.

```powershell
.\scripts\Build-G30HudTrial.ps1 -ReferenceRoot C:\path\to\BMW-iDrive6-CarPlay-HUD
```

The binary is `out/g30-hud-trial/hudplus-g30-trial`. The build folder includes the upstream PolyForm Noncommercial license and required notices. To build a Windows preview with MinGW, pass `-HostCompilerBin` pointing to the directory containing `gcc.exe` and `g++.exe`, then run:

```powershell
.\out\g30-hud-trial\hudplus-g30-preview.exe --preview 3200 P sample.ppm
```

## Check the windshield

With the car parked, cancel BMW and phone guidance, disconnect CarPlay, and stop any other HUD add-on. Enable the factory HUD and select windshield guidance in iDrive. Transfer the binary to `/dev/shmem/hudplus-g30-trial` on the NBT Evo `hu-omap` node using your usual ENET and SSH setup.

```sh
chmod 755 /dev/shmem/hudplus-g30-trial
/dev/shmem/hudplus-g30-trial --parked-no-route 3200 P
cat /dev/shmem/hudplus-g30-trial.log
```

Look for the partly filled rev bar and a large **P** in the windshield during the 12-second run. Record what appeared and whether it cleared at exit. The program releases its window, sink subscription and temporary network alias on normal exit or Ctrl+C. If the process is forcibly killed or the Screen watchdog fires, reboot the head unit to clear the RAM-only trial state. The binary makes no flash filesystem changes.
