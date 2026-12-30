HUD Plus F34 6WB standalone parked test | v1.1.0-f34.1
NBT Evo ID6, factory 6WB and windshield HUD. Experimental. No F30 installation needed.

Stay in Park, stationary, with the factory HUD on. Cancel guidance and disconnect phone projection. Extract the whole ZIP to a writable folder. Connect Windows OpenSSH over ENET. Verify the host fingerprint. Default 169.254.199.99 forwards to hu-omap via hu-jacinto. For another address run HUD-Plus-F34.cmd -HeadUnit ADDRESS.

Open HUD-Plus-F34.cmd for each step.
D   Read-only scan. Check 82/02 device 0101, handle 10 at 252 x 116 and 13, 14, 17 at 250 x 116. Stop on mismatch.
I   Install the F34 vehicle-data plugin. Existing HUD Plus or ShiftLight installations block setup. Restart iDrive manually after success and wait for it to finish loading.
S   Check for the installed plugin and a vehicle snapshot. Stop if disabled or missing data. Leave the iDrive controls alone. The PC controls the test.
R   Run the temporary rev band trial for up to 25 seconds. T runs Minimal. Keep ENET connected and remain parked. Check speed visibility, alignment and cleanup. If the image remains, restart iDrive while parked.
S   Save status and logs before removal.
U   Remove the marked HUDPlusF34 plugin and its settings. Restart iDrive manually. To reinstall, uninstall and restart first.

The plugin persists until removed. No worker auto-starts. Drawing targets only 82/02. The scan reads both terminals. Both use the firmware socket preload. Legacy SSH host key and MAC support is scoped to these connections.
Save windshield photos, logs and Diagnostic/logs. Review for private information before sharing. Licenses and notices are in Diagnostic.
