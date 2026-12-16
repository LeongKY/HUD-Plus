#!/bin/bash
# Builds the head-unit files into out/ (ARMv7, QNX 6.5, freestanding, clang + ld.lld only, no QNX SDK), checks every
# library's imports, and runs the host tests (Linux or Mac). See NOTICE for attribution.
set -e
cd "$(dirname "$0")/.."
sha() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
CF=(-target armv7-none-eabi -march=armv7-a -mfloat-abi=soft -ffreestanding -fPIC -Os -mno-unaligned-access
    -fvisibility=hidden -fno-unwind-tables -fno-asynchronous-unwind-tables -nostdlib
    -Wall -Wextra -Werror -Wno-incompatible-library-redeclaration -Wno-builtin-requires-header)
LLD=${LLD:-$(command -v ld.lld)} || { echo "ld.lld not found"; exit 1; }
LD=($LLD -shared -z max-page-size=4096 -z common-page-size=4096 -z norelro -z noseparate-code --no-rosegment
    --hash-style=sysv --no-eh-frame-hdr -z nognustack --allow-shlib-undefined)
NM=${NM:-$(command -v llvm-nm || command -v nm)}
mkdir -p out/stubs out/plugin
echo > out/stubs/empty.c
clang "${CF[@]}" -x c -c out/stubs/empty.c -o out/stubs/empty.o
"${LD[@]}" -soname libc.so.3 -o out/stubs/libc.so.3 out/stubs/empty.o
"${LD[@]}" -soname libsocket.so.3 -o out/stubs/libsocket.so.3 out/stubs/empty.o
bad=0

# the worker (SL_MODE=service from the plugin, or SL_MODE=sport / clear / trace by hand)
OBJS=()
for s in qnx dsi hud logic stages gate util sporthud bitmap tvhud mhud hudplus; do
  if [ "${F15_HUD_PLUS:-0}" = 1 ] && [ "$s" = hudplus ]; then
    clang "${CF[@]}" -DF15_HUD_PLUS_WORKER -c src/$s.c -o out/$s.o
  else
    clang "${CF[@]}" -c src/$s.c -o out/$s.o
  fi
  OBJS+=(out/$s.o)
done
"${LD[@]}" -soname libhudplus.so -o out/libhudplus.so "${OBJS[@]}" -Lout/stubs -l:libsocket.so.3 -l:libc.so.3
ALLOW=" dlopen dlsym dlerror pthread_create usleep clock_gettime write snprintf getenv memcpy memset _exit read open close signal kill getpid unlink rename time lseek "
for s in $($NM -D -u out/libhudplus.so | awk '{print $NF}'); do
  [[ "$ALLOW" == *" $s "* ]] || { echo "unexpected import in libhudplus.so: $s"; bad=1; }
done
exported=$($NM -D --defined-only out/libhudplus.so | awk '{print $NF}' | grep -v -E '^(_end|_edata|__bss_start)$' || true)
[ -z "$exported" ] || { echo "unexpected exports in libhudplus.so:"; echo "$exported"; bad=1; }

# the My Vehicle menu plugin (C++, PolyForm Noncommercial: see NOTICE)
CXF=(-target armv7-none-eabi -march=armv7-a -mfloat-abi=soft -ffreestanding -fPIC -Os -mno-unaligned-access
     -fno-exceptions -fno-rtti -nostdlib -fvisibility=hidden -fno-unwind-tables -fno-asynchronous-unwind-tables
     -Wall -Wextra -Werror -Wno-incompatible-library-redeclaration -Wno-unused-parameter)
clang++ "${CXF[@]}" -x c++ -c src/hudplus_plugin.cpp -o out/hudplus_plugin.o
printf '.data\n.globl __exidx_end, __bss_start, _end, _edata, __exidx_start\n__exidx_end: __bss_start: _end: _edata: __exidx_start: .word 0\n.text\n' > out/stubs/fw.s
for s in $($NM -u out/hudplus_plugin.o | awk '{print $NF}' | grep '^_ZN3bmw'); do printf '.globl %s\n.type %s,%%function\n%s: bx lr\n' $s $s $s >> out/stubs/fw.s; done
clang -target armv7-none-eabi -march=armv7-a -mfloat-abi=soft -c out/stubs/fw.s -o out/stubs/fw.o
"${LD[@]}" -soname libAppFramework.A.so -o out/stubs/libAppFramework.A.so out/stubs/fw.o
"${LD[@]}" -soname libCoreFramework.A.so -o out/stubs/libCoreFramework.A.so out/stubs/empty.o
"${LD[@]}" -soname libHUDPlus.so -o out/plugin/libHUDPlus.so out/hudplus_plugin.o -Lout/stubs -l:libAppFramework.A.so \
  -l:libCoreFramework.A.so -l:libc.so.3
ALLOW3=" malloc free memcpy memset open read write close unlink rename kill snprintf spawn waitpid sigfillset sigemptyset __get_errno_ptr usleep pthread_create dlopen dlsym clock_gettime "
FW3=" _ZN3bmw11BasicStringIcEC1EPKc _ZN3bmw11BasicStringIcED1Ev _ZN3bmw9PluginApp10addHandlerEjRKNS_8DelegateIbRKNS_6ParcelEvvvEE _ZN3bmw9PluginApp11updateModelEjb _ZN3bmw9PluginApp6onInitEv _ZN3bmw9PluginAppC1ERNS_11IDispatcherENS_11BasicStringIcEEjjNS_20RHMIInterfaceVersionERKNS_6BundleES8_ "
for s in $($NM -D -u out/plugin/libHUDPlus.so | awk '{print $NF}'); do
  [[ "$ALLOW3$FW3" == *" $s "* ]] || { echo "unexpected import in libHUDPlus.so: $s"; bad=1; }
done
exported=$($NM -D --defined-only out/plugin/libHUDPlus.so | awk '{print $NF}' | grep -v -E '^(_end|_edata|__bss_start|__exidx_start|__exidx_end)$' || true)
[ "$exported" = "pluginAppInfo" ] || { echo "libHUDPlus.so must export only pluginAppInfo:"; echo "$exported"; bad=1; }
[ $bad = 0 ] || exit 1
cp plugin/HUDPlus.manifest plugin/HUDPlus.xml out/plugin/
python3 -m zipfile -c out/plugin/HUDPlus_ALL_Images.zip plugin/images/*.png
python3 -I tests/test_plugin.py plugin/HUDPlus.xml plugin/HUDPlus.manifest src/hudplus_plugin_ids.h src/hudplus_plugin.cpp | tail -1

# host tests
cc -O1 -Wall -Wextra -Werror -Isrc tests/test_pure.c src/hud.c src/logic.c src/util.c -o out/test_pure
out/test_pure tests/data/obd-rev-blips.txt | tail -1
cc -O1 -Wall -Wextra -Werror -Isrc tests/test_gate.c src/gate.c -o out/test_gate
out/test_gate | tail -1
cc -O1 -Wall -Wextra -Werror -Isrc tests/test_stages.c src/stages.c src/hud.c src/logic.c src/util.c -o out/test_stages
out/test_stages tests/data/cd0-broadcast.txt tests/data/drive-2026-11-19.txt | tail -1
cc -O1 -Wall -Wextra -Werror -Isrc tests/test_sport.c src/sporthud.c src/hud.c src/util.c -o out/test_sport
out/test_sport out/sport-calls.txt | tail -1
cc -O1 -Wall -Wextra -Werror -DF30_HUD_PLUS_WORKER -Isrc tests/test_mhud.c src/mhud.c src/bitmap.c src/util.c -o out/test_mhud
out/test_mhud
sha out/libhudplus.so out/plugin/*
