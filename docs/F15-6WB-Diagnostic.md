# F34 6WB read-only diagnostic

Extract the folder and run Run-F15-6WBProbe.cmd while parked over ENET. The shared launcher uses 169.254.199.99 by default. Verify the SSH fingerprint. The temporary probe queries both 82/00 and 82/02 with ImageGetSize and preloads /fs/sda0/lib/libsocket.so.3. It installs no plugin and draws nothing. Save both files under logs. Check 82/02 for 252 x 116 on handle 10 and 250 x 116 on 13, 14 and 17.
