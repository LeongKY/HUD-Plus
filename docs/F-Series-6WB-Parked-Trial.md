HUD Plus F-series 6WB automatic parked test | v1.1.0-6wb.5
NBT Evo ID6, factory 6WB and windshield HUD. Experimental. No F30 installation needed.

Stay in Park, stationary, with the factory HUD on. Cancel guidance and disconnect phone projection. Extract the whole ZIP to a writable folder. Connect Windows OpenSSH over ENET. Verify the host fingerprint. Default 169.254.199.99 forwards to hu-omap via hu-jacinto. For another address run HUD-Plus-6WB.cmd -HeadUnit ADDRESS.

Extract to a NEW folder. Open HUD-Plus-6WB.cmd for each step. Do not mix with older F30/F15 trial files.
The bundled iDrive plugin supplies Park, speed and navigation data. If you start R or T first, you can accept or cancel installation. Installation never starts drawing.
If 6wb.4 is already installed, use S and skip I. Do not install the standard F30 package.
D   Read-only scan. Exactly one of 82/00 and 82/02 must report handle 10 at 252 x 116 and 13, 14, 17 at 250 x 116. Otherwise stop and save logs.
I   Install the 6WB vehicle-data plugin. Existing HUD Plus (including F34) or ShiftLight installations block setup. Restart iDrive manually after success and wait for it to finish loading.
S   Check for the installed plugin and a vehicle snapshot. Stop if disabled or missing data. Leave the iDrive controls alone. The PC controls the test.
R   Run the temporary rev band trial for up to 25 seconds. T runs Minimal. Keep ENET connected and remain parked. Check speed visibility, alignment and cleanup. If the image remains, restart iDrive while parked.
S   Save status and logs before removal.
U   Remove the marked HUDPlus6WB plugin and its settings. Restart iDrive manually. To reinstall, uninstall and restart first.

The plugin persists until removed. No worker auto-starts. At every R or T startup the worker scans both registered terminals and draws only on the unique match. If both or neither match it stops. Read the selection in logs. The scan reads both terminals. Both preload libsocket.so.3 when available. Legacy SSH host key and MAC support is scoped to these connections.
Save windshield photos, logs and Diagnostic/logs. Review for private information before sharing. Licenses and notices are in Diagnostic.
