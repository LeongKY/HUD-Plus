# How we got a full-width navigation surface on the BMW F15 HUD

## What worked on this car

The verified car was a BMW F15 with NBT Evo and a factory windshield HUD. It exposed two **286 × 150** junction bitmap surfaces through the cluster's MOST HUDTerminal service. HUD Plus used **handle 21**, selected with the factory junction visibility sequence. The custom rev band, gear and driving mode used this surface. The distance bar was hidden.

This is a result for one cluster configuration. An F30 or F80 may expose different surfaces, including a 250 × 116 bitmap on handle 19. Model, head unit, cluster, firmware and coding are worth recording independently. The old aftermarket graphics buffer did not establish what the factory junction path could display.

![Five decoded factory F15 junction images, with white direction arrows over orange road layouts](images/f15-factory-junction-wide-view.png)

*Factory F15 wide view. These five junction bitmaps were decoded from the outgoing MOST capture and arranged in a single image. Each used a 286 × 150 surface on handle 21 or 22. The image shows the transmitted artwork rather than the windshield projection.*

## 1. Establish a factory baseline

1. Enable navigation in the windshield HUD. Confirm it is on by showing factory guidance. Early tests on the F15 were misleading when the windshield HUD was switched off.
2. Identify a route or junction where the factory display shows an extended junction graphic. Photograph or describe the left and right edges and whether a distance bar is present. Record the route event time for correlation. Share cropped images or redacted packet summaries if the route reveals private locations.
3. Query image sizes through HUDTerminal **FBlock 0x82, instance 0x00**, using **ImageGetSize (0xC04)**. Record the service address and both the returned dimensions and result status. On the F15, the service was registered at **0x0101**. Resolve it from the registry on other cars.

| F15 handle | ImageGetSize result | Observed use |
| --- | --- | --- |
| 19 (`0x13`) | 0 × 0 | The probe found no 250 × 116 bitmap surface there |
| 20 (`0x14`) | 0 × 0 | Junction distance bar, controlled separately |
| 21 (`0x15`) | 286 × 150 | Verified full-width bitmap surface |
| 22 (`0x16`) | 286 × 150 | Factory alternate junction surface |

A handle reporting 0 × 0 can still perform a function. A handle reporting the expected dimensions and acknowledging a draw can still remain invisible.

## 2. Capture the head unit's outgoing commands and the cluster's replies

On this F15, the useful traffic was on the head unit's **`veom0`** interface. The DSI connection of interest was TCP port **5555** between the two onboard DSI endpoints. Use your head unit's connection table and a short parked capture to identify those endpoints. A broad Android Auto log or cluster-reply-only trace can help locate the event, but neither proved the full bitmap bytes the factory head unit sent.

For a parked preflight, use a full packet snapshot (the `tcpdump -s 0` option) and record until a known factory navigation action occurs. Check that both TCP directions have data, that the command can be reassembled, and that at least one corresponding cluster acknowledgement is visible. The first useful parked capture confirmed the transport with visibility, polygon and size calls. The large junction bitmap appeared in the drive capture.

For a drive capture on this head unit, a temporary detached recorder was started over ENET while parked, with a time limit and a USB destination for the raw packet capture. We checked that it was listening, completed the drive with the laptop disconnected, then stopped it while parked and checked that the recorder closed the file cleanly. The raw PCAP workflow used USB. The installed HUD Plus failure log described below uses the head unit's persistent storage and needs no stick.

### Run the capture tools

The [capture tools](../scripts/most-capture/) run from Windows with OpenSSH and access to your own NBT Evo. The head unit needs `tcpdump` and a writable USB stick. The scripts run a packet recorder on the head unit and do not write HUD messages or install a plugin. Use the analyzer on the laptop with Node.js 22 or newer.

**Parked preflight.** From the repo root, connect ENET and run the command below. Enter the head unit SSH password. Wait for **Capture running**, then start factory guidance. It records for 60 seconds by default and writes a PCAP and statistics per interface. Use the USB directory printed by the script.

```powershell
.\scripts\most-capture\Test-F15MostSendCapture.cmd -Seconds 60
```

The default preflight checks the F15's candidate interfaces and discovers endpoints from the MOST service's open sockets. Check `most-sockets.txt` and `filter.txt` to see what it selected. Use `-Interface veom0 -Port 5555` to focus on a known interface and port, or use an alternate interface and port you identified on your own car. With PowerShell, the `.ps1` accepts an array for `-Interface`. `-IncludeHex` also embeds packet data in the local log when the head unit has `od`. The raw PCAP files are always written to USB.

**Detached drive capture.** Use this only after the parked preflight shows the relevant bidirectional traffic. Start while parked. Keep the USB stick connected and wait for **RECORDING** and the detached-recorder confirmation before disconnecting ENET. Save the eight-character capture ID.

```powershell
.\scripts\most-capture\Start-F15MostDriveCapture.cmd -Seconds 2700
```

The recorder uses `veom0`, TCP port 5555, and the two observed F15 endpoints by default. For a different car, pass the values found in your own parked capture with `-Interface`, `-Port`, `-EndpointA`, and `-EndpointB`. Pass `-HeadUnit` to either script if your ENET SSH address differs from the default. The recorder ends after the requested duration. To check or stop it early, reconnect ENET while parked and substitute your capture ID:

```powershell
.\scripts\most-capture\Start-F15MostDriveCapture.cmd -Status a1b2c3d4
.\scripts\most-capture\Start-F15MostDriveCapture.cmd -Stop a1b2c3d4
```

Wait for **COMPLETE** before unplugging the USB stick. Keep `most.pcap`, `filter.txt`, `interface.txt`, the UTC start/end files, and the recorder statistics together. Before sharing a trace, check it for private locations or identifying details.

**Analyze the capture.** Pass the drive PCAP or any of the preflight's per-interface PCAPs to the analyzer. Use `--hud-node` if the cluster's measured MOST address differs from `0101`. `--details` prints the frame direction, function, operation, transport, payload length and first 16 payload bytes.

```powershell
node .\scripts\most-capture\Analyze-F15MostSendCapture.js --details 'D:\F15-MOST-drive-a1b2c3d4\most.pcap'
```

This analyzer recognizes the DSI framing and HUDTerminal records observed on the F15. Its exact-echo count is a cross-check, not a complete command-to-reply pairing. A classic PCAP with no decoder matches can still contain useful traffic on different firmware or a different transport.

When decoding the capture:

1. Reassemble the TCP stream by sequence number before looking for DSI messages. A complete bitmap can span many TCP packets. Keep the direction of each stream.
2. Identify complete HUDTerminal requests and correlate their replies using destination, function, acknowledgement type, handle, and time. HUDTerminal calls in the test used StartResultAck (operation **0x06**). The success reply was ResultAck (**0x0D**, displayed as decimal 13 in the logs).
3. Locate the first large **0xC05** request near the observed junction. Record the full payload length, transport field, handle, leading bytes and reply. Look for the next visibility calls and the distance bar change.
4. Compare a second junction on the other buffer. On the F15, five factory junction uploads used transport type **3**, alternated between handles 21 and 22 and carried about **21–22.5 kB** each. The captured acknowledgement data included `00 15 01 01` for handle 21 and `00 16 01 01` for handle 22. Some decoded pictures reached x=285 on the 286-pixel canvas.

## 3. Reproduce the presentation while parked

Earlier vector outlines, bitmap uploads with a different header, and tries using junction frame 3 or the distance bar independently did not show a full-width image. The successful parked proof replayed the observed bitmap envelope and visibility order:

| Order | HUDTerminal function | Payload bytes | Purpose |
| --- | --- | --- | --- |
| 1 | `0x204` | `00 03 00` | Hide junction frame 3 during preparation |
| 2 | `0x204` | `00 15 00` | Hide target surface 21 |
| 3 | `0x204` | `00 16 01` | Select alternate surface 22 during preparation |
| 4 | `0x220` | `00 15` | Remove old items on the target surface |
| 5 | `0x204` | `00 14 00` | Hide the junction distance bar |
| 6 | `0xC05`, transport 3 | `00 15 00 00 00 00 01 01 01 01` then encoded bitmap | Upload image to handle 21 at (0,0) |
| 7 | `0x20E` | `00 16 00 15` | Switch from surface 22 to 21 |
| 8 | `0x20E` | `00 01 00 03` | Switch from frame 1 to frame 3 |

Use acknowledgements to decide whether to continue. For the parked visual check, we drew a white horizontal line with distinct markers at the left, centre and right. The successful 2,418-byte test showed the line across the available width. Checking both ends distinguished a complete display from a clipped image.

Run the parked test with factory and phone guidance cancelled and any other HUD overlay disabled. Stop drawing when another client takes over. If the terminal reports different surface sizes, capture what the car actually does before trying these writes.

## 4. Turn the test pattern into a live HUD

The verified version replaced bitmap ID 1 in place on handle 21 after the initial presentation. Each successful update reused the visible frame, so it did not need a hide, clear or visibility swap for every RPM change. The F15 worker requested a minimum **90 ms** interval for RPM-only updates, with an update eligible sooner when the gear or mode changed. The clock and cluster acknowledgement still determined the actual refresh time.

The data sources observed on the F15 were:

| Display data | MOST signal observed on this F15 |
| --- | --- |
| Engine RPM | Vehicle FBlock `0x05/0x00`, function `0xCD0`. First two bytes interpreted big-endian and divided by four. |
| Transmission gear | `0x05/0x00`, function `0x228`, one-byte gear value. Compare it against the car’s actual gear display and save the mapping for that configuration. |
| Driving profile | `0x05/0x00`, function `0xC73`, four-byte response on this car. Compare the mode end of the message with the iDrive indication. Test Comfort+ and Eco Pro+ explicitly if coded. |

The user-approved layout used a closed lower end of the rev band, readable RPM scale labels, a yellow zone from about **6,800 RPM**, a red zone from **7,500 RPM**, and a red marker at the live RPM. Test the visible area on the windshield before using the full canvas for text. Our first layouts clipped the **0** and the lower edge of the rev band even though the uploaded bitmap dimensions were correct.

## 5. Give navigation priority

- Check factory guidance status before claiming the frame and while drawing. If a factory route begins, stop replacing the bitmap. The parked F15 accepted a frame 3 → 1 release when HUD Plus still owned the display.
- Give Android Auto room to claim the HUD before it sends its first arrow. Waiting only for an arrow-already-shown marker was insufficient because Android Auto could interpret HUD Plus's traffic as factory navigation and wait for it to stop.
- On the verified build, HUD Plus used route state from Android Auto's live RAM log and its HUD guidance marker. A short tail could miss an older inactive entry. Reading the existing log once, then following appended entries, fixed that case. A freshly connected session could also begin without an explicit idle line. The worker checked for a live log and startup evidence before treating that session as idle.
- Once another client is already drawing, avoid clearing its shared frames. Resume after the route has ended and the display has been quiet. In the parked test, Android Auto's arrow took about **five seconds** to appear after release. The rev band returned after cancelling the route with the phone still connected.

Verify both navigation sources separately. A passing test includes the arrow actually appearing, the rev band staying clear during guidance, and the rev band returning after cancellation.

## 6. Diagnose a black screen from the right log

For an apparent dropout, capture enough data to distinguish a failed upload, an intentional handoff, and an actual worker exit. Our early drive log had six failures followed by a redraw **7–8 seconds** later from the same worker PID. It did not include the failed bitmap reply, so those records could not establish the failure reason or show whether a gear change caused it.

The diagnostic worker records failed **C05** uploads with the timestamp, attempted RPM and gear, previous displayed RPM and gear, payload length, elapsed time, and reply operation and bytes when present. It distinguishes a timeout from an error acknowledgement or local send/encode failure. These events go to the app's persistent **`events.log`** and rotated **`events.old.log`**. For live context, retrieve the worker log from RAM before rebooting if possible. On older installs those RAM filenames retain the original internal app name.

When comparing runs, mark whether navigation was active and check whether the next frame setup succeeded. Capture ordinary use and note the time of a visible event when safely parked. Avoid inferring a causal gear-change bug from the symptom alone.

## What is verified and what remains

The factory-surface method, live rev band and navigation handoff were demonstrated on the F15 in earlier HUD Plus builds. V1.0.3 was installed and parked testing showed a laggy fade and a single visible About line. V1.0.4 presents the first frame at full brightness and uses separate About rows.

Evidence for this guide came from the F15 handle scan, the parked send-side capture, five decoded factory junction updates from the drive capture, parked visual feedback, and the persistent worker logs. For another car, collect the same evidence before treating a matching model name or an acknowledgement as confirmation.
