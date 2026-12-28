# HUD Plus changelog

## 1.1.1

- Corrected the G-series drive-mode labels for Sport, Sport Plus, Sport Individual, Comfort, Eco Pro, and Eco Pro Individual in Rev band and Minimal.
- Included Sport Individual in the G-series Sport-only filter.

## 1.1.0

- Added **G30** to the Windows HUD profile selector, with install, update, uninstall, and log collection over ENET. Existing Automatic detection continues to serve F15 and F30.
- Added the shared iDrive settings to G30, including Rev band, Minimal, rev range, shift point, Shift Indicator, Night mode, and the SPORT filter.
- G30 updates preserve the enable state, settings, and existing connector when available. The installer offers recovery for an empty lock left by an older G30 installer.

## 1.0.9

- Fixed Android Auto handoff on F30. HUD Plus stays visible while Android Auto is connected without an active route, yields when guidance starts, and returns after the route ends and the HUD is quiet.

## 1.0.8

- Fixed the Windows installer and drive-log collector exiting with code 255 when an older SSH client rejects 'accept-new'.
- Select a compatible OpenSSH client before connecting and show upgrade instructions if none is available. SSH continues to reject changed host keys.

## 1.0.7

- Added a Windows installer window with **Install**, **Update**, and **Uninstall** buttons, profile selection, and an editable head unit address.
- Added a masked SSH password field in the installer window. The field clears after each action.
- The installer window requests an iDrive restart after a successful install, update, or uninstall. **Get logs** saves the HUD Plus drive log over ENET.
- Added **Rev bar range** for F15 and F30. Choose 4,000 to 8,000 RPM in 1,000 RPM steps, with 8,000 RPM as the default. Tick labels use whole thousands, the yellow and red zones stay at the end of the scale, and the bar stays full above the selected maximum. The shift indicator still uses its own RPM setting.
- Install, update, uninstall, and log collection show progress and results in the installer window. The iDrive restart runs after the installer reports completion.
- The installer opens without a PowerShell console and shows a **Done** dialog when the head unit confirms completion. All Rev bar ranges share the same ending line.
- The Windows installer title includes the package version and **@LeongKY**. The README shows the installer window before the setup steps.

## 1.0.6

- Added a universal Windows installer that detects the HUD profile, defaults to F30 when undetected, and keeps the installed profile on update.
- Added the Minimal HUD Style with a full-width M-colour line above the live gear and drive mode. The style choice is saved and updates the HUD while it is running.
- Added a parked Minimal preview with a sample gear and mode.
- Confirmed the installed Minimal layout on the F15 windshield.
- Added a separate F30 build with Rev band and Minimal layouts fitted to the 250 × 116 factory HUD surfaces.
- F30 Rev band uses a cropped overlay for live RPM and the shift indicator, with separate updates for gear and drive mode. F30 Minimal uses double buffering.
- Verified both styles on a parked 2016 BMW 330e (F30), including live RPM, shift-light, gear, and drive-mode changes. See the [car compatibility list](docs/COMPATIBILITY.md).
- Fixed CarPlay navigation overlap on the F15 and F30. HUD Plus hides during active guidance and returns after the route ends.

## 1.0.5

- Recover from a C05 bitmap slot rejection by preparing fresh vehicle data on the hidden junction surface and swapping after the upload is acknowledged. If the hidden upload fails, keep the last good frame visible and retry after a delay. Navigation retains priority.
- Added an independent Shift Indicator switch and a Night mode switch that allows the HUD colours to follow the car's day/night setting. Simplified the About page.
- Moved Rev band to a HUD Style page with a selectable tile and an in-tile thumbnail and name. The 1440 × 540 layout has room for three styles per row.
- Confirmed the larger Rev band tile on the F15's 1440 × 540 iDrive screen.
- Grouped the build, deployment, preview, and logging scripts under `scripts/`.
- Added the top shift light. Amber segments build inward starting 750 RPM below the selected shift point, and the red centre flashes at and above it.
- Expanded the iDrive **Shift point** menu to 19 choices from 2,000 to 6,500 RPM in 250 RPM steps. Existing selections are retained.
- Added temporary above- and below-bar previews using simulated RPM. They read the iDrive shift point by default.
- Added a shift-light diagnostic summary with the peak RPM, shift point at that peak, and highest stage acknowledged by the cluster.
- Confirmed the top shift light on the F15 with the live shift point set to 2,000 RPM.

## 1.0.4

- Removed the startup fade so the first HUD frame appears at full brightness.
- Split the About text into separate rows.
- Added drive-mode colours. Sport is red, Comfort is white, and Eco Pro is light blue, including each Plus variant.
- Shortened the recovery wait after Android Auto confirms guidance has ended.
- Enlarged and lowered the 2, 4, 6 and 8 scale labels. Moved 4 and 6 left and nudged the gear and mode label right.
- Preserved older update backups when installing another version.

## 1.0.3

- Reduced the initial automatic worker delay from 12 seconds to 3 seconds.
- Added a staged brightness fade on HUD startup.
- Added a short grace period during Android Auto connection so an idle handshake could leave the HUD visible. Active guidance retained priority.
- Made the drive-mode text taller and tried a wide About page with an iDrive rich-text label.

## 1.0.2

- Added the About page and read-only version row to the HUD Plus menu.
- Added standalone install, update, uninstall and restore scripts. Fresh installs select a free iDrive connector.
- Shortened the initial quiet period when the HUD was idle.
- Added the F15 wide HUD field guide, factory capture image and raw MOST capture scripts.

## 1.0.1

- Recovered Android Auto guidance state from the full RAM log and detected fresh idle sessions so the rev band could return while the phone stayed connected.
- Added persistent bitmap failure diagnostics with RPM, gear, cluster reply and upload timing. A USB stick was optional.

## 1.0.0

- Initial F15 build with a full-width rev band, gear, driving mode, and navigation handoff on the factory HUD.
