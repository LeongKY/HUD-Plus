# F34 6WB parked test v1.1.0-f34.1

Experimental, unverified on a car. For NBT Evo ID6 with factory Bosch 6WB and windshield HUD. Stay parked in P throughout, with factory HUD on, navigation cancelled and phone projection disconnected.

1. Extract everything. In HUD-Plus-F34-6WB-Diagnostic run Run-F15-6WBProbe.cmd (shared launcher name) over ENET. No plugin required. Verify the SSH fingerprint. Default address is 169.254.199.99.
2. Confirm device 0101 on 82/02 with handle 10 at 252 x 116 and 13, 14 and 17 at 250 x 116. Stop if different. Terminal 82/00 is queried only by the diagnostic.
3. Without the HUD Plus v1.1.0 F-series iDrive car-data plugin, stop here and send the logs. This package does not install a plugin. Keep HUD+ Enable off. Do not run the regular F30 worker.
4. With the plugin supplying Park, zero speed and idle guidance, run Run-F-Series-6WBTrial.cmd. The temporary worker checks the dimensions again before drawing the F30 layout on 82/02 for up to 25 seconds by default. No fallback to 82/00. Keep ENET connected. If the image remains, reboot iDrive while parked.
5. Check factory speed visibility, alignment and cleanup. Save a windshield photo and both logs from each launcher. Remove identifying information before sharing. A bitmap acknowledgement alone cannot confirm visibility.
