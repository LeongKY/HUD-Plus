# HUD Plus F30/F15 6WB parked trial

This experimental ENET package uploads a temporary worker that draws the stock F30 layout. It uses the existing HUD Plus v1.1.0 F-series iDrive plugin for Park, speed, drive mode, and navigation data. The worker reads RPM from MOST. The release profile and settings remain available in iDrive after the trial.

1. Park an F30 or F15 with Bosch 6WB, NBT Evo ID6 with SSH already available, and a working factory windshield HUD.
2. Keep the factory HUD turned on. Turn the installed **HUD+ Enable** switch off, cancel BMW navigation, and disconnect CarPlay or Android Auto.
3. Extract the ZIP, connect the Windows PC by ENET, and run **Run-F-Series-6WBTrial.cmd**. The default address is `169.254.199.99`. To select Minimal, run the launcher with `-Layout Minimal`.
4. Check the rev bar, P, drive mode, factory speed and whether the layout looks level from the driver’s seat. Take a parked photo and save the log.

The worker requires Park, zero speed, and idle navigation. It checks the four measured surfaces on terminal 82/00 before drawing. If 82/02 registers or the dimensions differ, it stops before drawing and the included diagnostic can collect terminal sizes. The run ends after 25 seconds by default. If the overlay remains after a lost connection, reboot iDrive while parked.

The launcher and diagnostic support the older NBT Evo SSH host key and message authentication code for their ENET connections. If prompted, verify the head unit's fingerprint before accepting it. If SSH exits with code 255, check the SSH log. A `no matching MAC found` message occurs before the password prompt.

Share the model year, NBT Evo firmware, whether the cluster is a retrofit, and the log in `logs`. Review the log before posting it publicly. The two Bosch firmware families displayed this bitmap layout in HMIEmu. The actual iDrive worker and windshield projection need the parked-car test.
