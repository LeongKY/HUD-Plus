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
    target = 2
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
                if ((block, instance, function, operation) == (0x82, target, 0xC05, 0xD)
                        and len(payload) == 4 and payload[:3] == b"\x00\x13\x00"):
                    bitmap_acks.add(payload[3])
                if block == 0x82 or function in (0xA01, 0xCFF):
                    print(f"MOST response {block:02x}/{instance:02x} {function:03x}/{operation:x} "
                          f"{payload.hex()}", flush=True)

        def calls(steps):
            segments = 0
            for function, payload in hudterm.calls(steps):
                send(0x82, target, function, 6, payload)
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

        capture("00-factory")
        for _ in range(8):
            send(2, 0, 0xA00, 0xC, b"\x01")
            pump(1)
        for inst in [2,0]:
            send(0x82,inst,0,1,b"")
            pump(1)
        import ctypes, re
        choose = ctypes.CDLL("./select.so").choose
        sizes = (ctypes.c_uint * 16)()
        for target in (0,2):
            calls(["setup"])
            pump(3)
            for h in (16,19,20,23):
                send(0x82,target,0xc04,6,bytes([0,h]))
                pump(.6)
        pump(3)
        trace=(family/"run/mips.txt").read_text()
        for inst, data in re.findall(r"\(82, ([02]), C04, D: ([a-fA-F0-9]{12})\)",trace):
            h,w,y=struct.unpack(">HHH",bytes.fromhex(data))
            i=int(inst)*4+2*(16,19,20,23).index(h)
            sizes[i],sizes[i+1]=w,y
        print("SIZES",list(sizes),"BOTH",choose(sizes))
        assert choose(sizes)==-2
        for only in (0,2):
            # Isolate each registry entry, keeping all firmware response bytes.
            single=(ctypes.c_uint*16)()
            i=only*4
            single[i:i+8]=sizes[i:i+8]
            target=choose(single)
            print("SELECTED",target)
            assert target==only
            capture(str(target)+"-before")
            calls(["show:0x10,0x13","clear:0x13"])
            for name in ["sport","minimal"]:
                bitmap_acks.clear()
                count=calls([f"bitmap:0x13:0,0:250x116:file={name}.rgba"])
                pump(7)
                print("RESULT",target,name,count,sorted(bitmap_acks))
                capture(str(target)+"-"+name)
                calls(["clear:0x13"])
            calls(["hide:0x13,0x10"])
            pump(6)
            capture(str(target)+"-cleanup")
replay(argparse.Namespace(work=Path("work"),output=Path("auto"),host=Path(".")))
