# Car compatibility

| BMW | Head unit and HUD | Verified display | Build command |
| --- | --- | --- | --- |
| X5 F15 | NBT Evo ID6 and factory MOST windshield HUD | Installed and driven on one car. Rev band and Minimal use the 286 × 150 factory junction surfaces on handles 21 and 22. Intermittent Rev band bitmap rejects are still under investigation. | `.\scripts\Build-F15HudPlus.ps1` |
| 3 Series F30 | NBT Evo ID6 and factory MOST windshield HUD | Installed and verified while parked on one car. Rev band and Minimal fit the 250 × 116 surfaces on handles 19 and 20. Live RPM, shift light, gear, and drive-mode changes were checked. A road test is pending. | `.\scripts\Build-F15HudPlus.ps1 -F30HudPlus` |

The car model alone doesn’t determine compatibility. The instrument cluster, its coding, and where it sends the navigation graphics can change the available HUD surfaces. Other configurations, including F31 and F80, are unverified for these builds.

## F15

The worker checks both 286 × 150 surfaces before drawing. See the [F15 wide HUD field guide](F15-Wide-HUD-Field-Guide.md) for the factory capture and parked verification method.

The `-RevBandRefreshTest` and `-RevBandRecoveryTest` build switches produce separate F15 diagnostic workers. The slower refresh test still saw cluster error `06 07`. The recovery worker adds a bounded retry and rebuild path. Its long-drive results are pending.

## F30

The wide layout uses frame 16 and handles 19 and 20. On the verified F30, handles 21 and 22 measured 14 × 54. The F30 worker checks the wide surfaces before drawing.

To preview the selected F30 layout while parked, build with `-F30LayoutPreview`, then run [Test-F30HudLayouts.ps1](../scripts/Test-F30HudLayouts.ps1) over ENET. This temporarily uploads a preview worker and removes it after the test. The preview can also test the two wide buffers, RPM overlay, and cropped gear and mode updates independently.
