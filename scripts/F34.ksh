set -eu
umask 077
D=/var/opt/hmi/data/ID5
P=$D/Plugins/HUDPlusF34
C=/dev/shmem/hudplus-f34-car
L=$D/.hud-plus-install-lock
W=$D/.f34-work.$$
A=ACTION_TOKEN
fail() { echo "$1" >&2; exit 2; }
owned() {
    test ! -L "$P" && test -f "$P/HUDPlusF34.manifest" && test -f "$P/f34-trial" &&
        grep -Fx 'F34-6WB-1' "$P/f34-trial" >/dev/null || fail 'No recognized F34 parked plugin.'
}
if [ "$A" = Status ]; then
    owned
    echo 'F34 plugin installed.'
    cat "$P/HUDPlusF34.manifest"
    if [ -f "$P/disabled" ]; then echo 'Plugin disabled by boot guard.'; fi
    if [ -s "$C" ]; then echo 'Last vehicle snapshot:'; cat "$C"; echo; else echo 'No vehicle data. Restart iDrive after install.'; fi
    if [ -f "$P/events.log" ]; then cat "$P/events.log"; fi
    exit 0
fi
test -d "$D/Plugins" || fail 'Missing ID5 Plugins directory.'
mkdir "$L" || fail 'Installer lock present.'
trap 'rm -rf "$L"' 0
trap 'exit 130' 1 2 15
mkdir "$W"
trap 'rm -rf "$W" "$L"' 0
test ! -e /dev/shmem/hudplus-6wb-parked-trial || fail 'Trial running. Wait for completion.'
if [ "$A" = Uninstall ]; then
    owned
    mv "$P" "$W/removed"
    rm -f "$C"
    echo 'F34 plugin removed. Restart iDrive now.'
    exit 0
fi
test "$A" = Install || fail 'Unknown action.'
for dir in HUDPlus HUDPlusF34 HUDPlusG30 ShiftLight; do
    if [ -e "$D/Plugins/$dir" ] || [ -L "$D/Plugins/$dir" ]; then fail "Existing $dir. No changes."; fi
done
test -r /fs/sda0/lib/libsocket.so.3 || fail 'Missing F34 socket library.'
used=' '
for file in "$D"/Plugins/*/*.manifest "$D"/PluginsCoded/*/*.manifest /opt/hmi/ID5/data/ro/Plugins*/*/*.manifest; do
    [ -f "$file" ] || continue
    ids=$(sed -n 's/.*<id>[[:space:]]*\([0-9][0-9]*\)[[:space:]]*<\/id>.*/\1/p' "$file")
    for id in $ids; do used="$used$id "; done
done
connector=
for id in 230 231 232 233 234 235 236 237 238 239; do
    case "$used" in *" $id "*) continue ;; esac
    connector=$id
    break
done
test -n "$connector" || fail 'No free connector.'
S=$W/stage
mkdir "$S"
cat > "$W/input"
test "$(wc -c < "$W/input")" -eq TOTAL_BYTES
EXTRACT_FILES
sed "s/<id>F34_CONNECTOR_ID<\/id>/<id>$connector<\/id>/" "$S/template" > "$S/HUDPlusF34.manifest"
grep -F "<id>$connector</id>" "$S/HUDPlusF34.manifest" >/dev/null
rm -f "$S/template"
echo F34-6WB-1 > "$S/f34-trial"
chmod 644 "$S"/*
chmod 755 "$S" "$S/libHUDPlusF34.so"
rm -f "$C"
test ! -e "$P"
mv "$S" "$P"
echo "F34 plugin installed on connector $connector. Restart iDrive now."

