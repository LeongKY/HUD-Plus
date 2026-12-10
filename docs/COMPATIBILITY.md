# Car compatibility

| Model year | BMW model | Verification |
| --- | --- | --- |
| 2016 | BMW X5 xDrive40e (F15) | Rev band and Minimal installed and tested on the road. Intermittent Rev band dropouts are under investigation. |
| 2016 | BMW 330e (F30) | Rev band and Minimal installed and verified while parked. Live RPM, shift light, gear, and drive mode were checked. A road test is pending. |

The car model alone doesn’t determine compatibility. The instrument cluster, its coding, and where it sends the navigation graphics can change the available HUD surfaces. Other configurations, including F31 and F80, are unverified for these builds.

## F15

The worker checks both 286 × 150 surfaces before drawing. See the [F15 wide HUD field guide](F15-Wide-HUD-Field-Guide.md) for the factory capture and parked verification method.

The `-RevBandRefreshTest` and `-RevBandRecoveryTest` build switches produce separate F15 diagnostic workers. The slower refresh test still saw cluster error `06 07`. The recovery worker adds a bounded retry and rebuild path. Its long-drive results are pending.

## F30

The wide layout uses frame 16 and handles 19 and 20. On the verified F30, handles 21 and 22 measured 14 × 54. The F30 worker checks the wide surfaces before drawing.

To preview the selected F30 layout while parked, build with `-F30LayoutPreview`, then run [Test-F30HudLayouts.ps1](../scripts/Test-F30HudLayouts.ps1) over ENET. This temporarily uploads a preview worker and removes it after the test. The preview can also test the two wide buffers, RPM overlay, and cropped gear and mode updates independently.
