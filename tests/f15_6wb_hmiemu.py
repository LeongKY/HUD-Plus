"""Send HUD Plus test artwork to the loopback MOST port of HMIEmu bmw-6wb."""
import argparse
import json
import os
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import time

from hmiemu.ports import hudterm
from hmiemu.ports.endpoints import pack_most, unpack_most


def replay(args):
    family = args.work / "bmw-6wb"
    ports = json.loads((family / "run/ports.json").read_text())
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    screenshot = family / "out/hud.png"
    settings = output / "settings"
    settings.mkdir(exist_ok=True)
    snapshot = output / "cds.bin"
    bitmap = output / "frame.rgba"
    args.host = args.host.resolve()
    dest = ("127.0.0.1", ports["most"]["port"])
    source = 0x100
    slot = "0x13"
    frame = "0x10"
    results = []
    counter = 0
    bitmap_acks = set()

    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as bus:
        bus.connect(dest)
        bus.settimeout(0.05)

        def send(block, instance, function, operation, payload):
            bus.send(pack_most(source, block, instance, function, operation, payload))

        def pump(seconds):
            stop = time.monotonic() + seconds
            while time.monotonic() < stop:
                try:
                    message = unpack_most(bus.recv(4096))
                except socket.timeout:
                    continue
                if not message:
                    continue
                _, block, instance, function, operation, payload = message
                if (block, function, operation) == (2, 0xA01, 1) and payload[:2] == b"\x52\x00":
                    send(2, 0, 0xA01, 0xC, b"\x01\x00\x52\x00")
                if (block, function, operation) == (0x52, 0xCFF, 2):
                    send(0x52, instance, 0xCFF, 0xC, b"\x00")
                if ((block, instance, function, operation) == (0x82, 0, 0xC05, 0xD)
                        and len(payload) == 4 and payload[:3] == b"\x00\x13\x00"):
                    bitmap_acks.add(payload[3])
                if block == 0x82 or function in (0xA01, 0xCFF):
                    print(f"MOST response {block:02x}/{instance:02x} {function:03x}/{operation:x} "
                          f"{payload.hex()}", flush=True)

        def calls(steps):
            segments = 0
            for function, payload in hudterm.calls(steps):
                send(0x82, 0, function, 6, payload)
                if function == 0xC05:
                    segments += 1
                pump(0.08)
            return segments

        def capture(label):
            try:
                shutil.copyfile(screenshot, output / (label + "-hud.png"))
            except FileNotFoundError:
                return False
            return True

        def sample(label, rpm, gear, mode, flags=(), day_night=1, guidance=0, flash_ms=0):
            nonlocal counter
            counter += 1
            for flag in ("on", "minimal-style", "sport-only", "night-mode",
                         "shift-indicator-off", "shift-rpm", "rev-max-rpm"):
                (settings / flag).unlink(missing_ok=True)
            for flag in flags:
                name, _, value = flag.partition("=")
                (settings / name).write_text(value + "\n")
            snapshot.write_bytes(struct.pack("<IiiiiiiI", counter, os.getpid(), rpm, gear,
                                             mode, guidance, day_night, counter))
            state = subprocess.check_output(
                [args.host, snapshot, settings, str(flash_ms), bitmap], text=True).strip()
            print(f"{label}: {state}", flush=True)
            data = bitmap.read_bytes()
            visible = any(data[3::4])
            shutil.copyfile(bitmap, output / (label + ".rgba"))
            calls([f"clear:{slot}"])
            bitmap_acks.clear()
            segments = 0
            if visible:
                segments = calls([f"bitmap:{slot}:0,0:250x116:file={bitmap}"])
            pump(args.dwell)
            saved = capture(label)
            results.append(dict(case=label, guidance=guidance, visible_artwork=visible, bitmap_segments=segments,
                                bitmap_acknowledgements=sorted(bitmap_acks),
                                screenshot_saved=saved, flags=list(flags), renderer=state))
            (output / "results.json").write_text(json.dumps(results, indent=2) + "\n")

        capture("00-factory")
        for _ in range(8):
            send(2, 0, 0xA00, 0xC, b"\x01")
            pump(1)
        # The external 6WB HUD profile uses 82/02. Read its known frame size
        # separately; the emulator's 82/00 junction-view handles belong to 82/00.
        send(0x82, 2, 0xC04, 6, b"\x00\x17\x01")
        pump(2)
        calls(["setup", f"size:{slot}"])
        pump(3)
        calls([f"show:{frame},{slot}"])
        try:
            sample("01-park-comfort", 850, 3, 3, ("on",))
            sample("02-park-sport", 3200, 3, 4, ("on",))
            sample("03-gear-two-minimal", 1800, 6, 7, ("on", "minimal-style"))
            for index, maximum in enumerate(range(4000, 8001, 1000), 4):
                sample(f"{index:02d}-range-{maximum}", 3700, 3, 4, ("on", f"rev-max-rpm={maximum}"))
            sample("09-shift-off", 5000, 4, 4, ("on", "shift-rpm=5000", "shift-indicator-off"))
            sample("10-shift-on", 5000, 4, 4, ("on", "shift-rpm=5000"))
            sample("11-shift-flash", 5000, 4, 4, ("on", "shift-rpm=5000"), flash_ms=400)
            sample("12-higher-shift-point", 5000, 4, 4, ("on", "shift-rpm=6000"))
            sample("13-night-disabled", 2300, 3, 3, ("on",), day_night=2)
            sample("14-night-enabled-day", 2300, 3, 3, ("on", "night-mode"))
            sample("15-night-enabled-dark", 2300, 3, 3, ("on", "night-mode"), day_night=2)
            sample("16-sport-only-comfort", 2300, 3, 3, ("on", "sport-only"))
            sample("17-sport-only-eco", 2300, 3, 7, ("on", "sport-only"))
            sample("18-sport-only-sport", 2300, 3, 4, ("on", "sport-only"))
            sample("19-sport-only-sport-plus", 2300, 3, 5, ("on", "sport-only"))
            sample("20-disable", 2300, 3, 3)
            sample("21-re-enable", 2300, 3, 3, ("on",))
        finally:
            calls([f"clear:{slot}", f"hide:{slot},{frame}"])
            pump(2)
            capture("22-after-cleanup")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", required=True, type=Path, help="path to f15_6wb_hud_host")
    parser.add_argument("--work", required=True, type=Path, help="HMIEmu work directory")
    parser.add_argument("--output", required=True, type=Path, help="test artifacts directory")
    parser.add_argument("--dwell", type=float, default=5.0, help="seconds to wait before each screenshot")
    replay(parser.parse_args())
