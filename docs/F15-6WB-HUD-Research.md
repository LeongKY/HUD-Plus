# F15 6WB HUD Plus bench test

This branch explores the F15 with a Bosch 6WB cluster, NBT Evo ID6, and a windshield HUD. The released F15 option has been tested with 6WA. The bench adapter reuses the F15 Rev band and Minimal artwork and fits it to the Bosch test slot. The installer and the existing F15, F30, and G30 workers are outside this prototype.

## Display protocol

- The existing F15 6WA profile uses the wide 286 × 150 MOST HUDTerminal layout. Its bitmap transport and handles are specific to that 6WA layout. [HUD Plus F15 field guide](F15-Wide-HUD-Field-Guide.md)
- Bosch F-series 6WB also uses MOST HUDTerminal (FBlock 0x82). HMIEmu documents a 250 × 116 junction-view bitmap on its 82/00 test terminal, with C05 format 0x81 and ABGR32 RLE. The F10/F25-style build of the Bosch firmware is the closest shipped HMIEmu target to this F15. Its XNF_HUD and BENZIN variants share software, and HMIEmu leaves variant coding unset. [HMIEmu 6WB family notes](https://github.com/st1ng/HMIEmu/blob/main/docs/families/bmw-6wb.md)
- Separate windshield HUD terminals at 82/02 are documented on other F-series 6WB cars. The probe checks that instance for geometry. It sends the artwork to the documented 82/00 emulator slot. The physical F15's 82/02 geometry, firmware coding, and parked route-idle behavior still need target-specific evidence. [NBT-AACP cluster guidance](https://github.com/valinet/nbt-aacp/blob/main/docs/CLUSTER-GUIDANCE.md)

## Local test

Build the host adapter on the same Linux VM that runs HMIEmu. It uses the shared settings and vehicle snapshot decoder with the existing F15 artwork.

```sh
mkdir -p out
cc -std=gnu99 -O2 -ffunction-sections -fdata-sections -c src/mhud.c -o out/mhud.o
cc -std=gnu99 -O2 -ffunction-sections -fdata-sections -c src/bitmap.c -o out/bitmap.o
cc -std=gnu99 -O2 -ffunction-sections -fdata-sections -c src/hud.c -o out/hud.o
cc -std=gnu99 -O2 -ffunction-sections -fdata-sections -c src/util.c -o out/util.o
c++ -std=gnu++98 -Wl,--gc-sections -Isrc tests/f15_6wb_hud_host.cpp \
  out/mhud.o out/bitmap.o out/hud.o out/util.o -o out/f15_6wb_hud_host
```

Use software units 16E5 through 16E9 at 007.000.001 from authorized PSdZData. Use HMIEmu's setup with variant `KOMBI-FPK_BO-KOMBI-XNF_HUD`, run `bmw-6wb`, and keep the ignition probe and zero-speed probe running. After the stock windshield picture appears, run the replay in the HMIEmu Python environment.

```sh
python tests/f15_6wb_hmiemu.py --host out/f15_6wb_hud_host \
  --work "$HMIEMU_WORK" --output out/f15-6wb-replay
```

The test sends simulated RPM, gear, drive mode, and day/night values to the renderer. It starts no navigation route and sends no route steps. It records the renderer output, HUD screenshots, and any MOST status messages. A saved screenshot must be inspected to establish whether the artwork actually reached the display.

## First bench result

HMIEmu booted software units 16E5 through 16E9 from PSdZData 4.60.11 using its shared `KOMBI-FPK_BO` recipe. The factory speed stayed visible, and the 82/00 terminal acknowledged the 0x81 bitmap messages. The windshield displayed Rev band at 3,200 RPM in Park/Sport, then the three-color Minimal line and gear 2/Eco Pro. Clearing the junction-view slot before replacing its contents removed the preceding Rev band during the style switch.

All 21 route-idle settings cases passed on the bench and the terminal acknowledged all 384 bitmap segments. The captures confirmed the five rev ranges, shift indicator on and off, both flash phases, night colors, Sport-only filtering, and disable/re-enable. The screenshots also showed the factory display after cleanup.

The separate query to 82/02 did not produce an observed reply on this bench. The F15 vehicle profile still needs a target-specific MOST trace or a parked test on an F15 fitted with a 6WB and windshield HUD. The bench model does not establish that the physical F15 accepts the emulator's 82/00 handles.
