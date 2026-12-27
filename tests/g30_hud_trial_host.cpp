// Host adapter for testing the parked trial's replay and frame in HMIEmu.
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "g30_hud_frame.hpp"
#include "g30_hud_guidance.hpp"
#include "g30_hud_vehicle.hpp"

int main(int argc, char** argv) {
    if (argc < 3) return 2;
    const bool withSettings = argc == 5;
    const bool automatic = (argc == 4 || withSettings) && strcmp(argv[1], "auto-frame") == 0;
    const bool live = (argc == 4 || withSettings) && (automatic || strcmp(argv[1], "live-frame") == 0);
    if (argc != 3 && !live) return 2;
    const bool blank = strcmp(argv[1], "blank") == 0;
    if (strcmp(argv[1], "frame") == 0 || blank || live) {
        hudplus::g30::VehicleSample sample = { blank ? -1 : 3200, 'P', "SPORT", 0 };
        if (live) {
            G30CdsSnapshot snapshot;
            if (!hudplus::g30::readSnapshot(argv[3], snapshot) || !hudplus::g30::decodeVehicle(snapshot, sample)) {
                fputs("No valid live CDS snapshot.\n", stderr);
                return 5;
            }
            if (automatic) {
                hudplus::g30::IdleGate gate;
                const bool idle = hudplus::g30::idleGuidance(snapshot);
                if (gate.ready(0, idle) || gate.ready(2999, idle) ||
                    gate.ready(3000, idle) != idle || gate.ready(3001, false) || gate.ready(5999, idle))
                    return 6;
                if (!idle) {
                    puts("Automatic HUD blocked by active or unknown guidance.");
                    return 7;
                }
                puts("Automatic HUD enabled after stable idle guidance.");
            }
            printf("Live CDS: %d RPM, gear %c, mode %s\n", sample.rpm, sample.gear, sample.mode);
        }
        const int stride = cp::hg::kBackingWidth * 4;
        std::vector<uint8_t> frame(stride * cp::hg::kBackingHeight);
        const G30HudSettings settings = withSettings ? readG30HudSettings(argv[4]) : G30HudSettings();
        if (!settings.allowsMode(sample.mode)) return 8;
        const G30HudAppearance appearance = settings.appearance(sample.rpm, sample.dayNight, 0);
        if (!renderTrialFrame(&frame[0], stride, 0x6520, sample.rpm, sample.gear, sample.mode,
                              withSettings ? &appearance : 0)) return 3;
        FILE* file = fopen(argv[2], "wb");
        if (!file) return 3;
        const bool wrote = fwrite(&frame[0], 1, frame.size(), file) == frame.size();
        const bool closed = fclose(file) == 0;
        return wrote && closed ? 0 : 3;
    }
    const long port = strtol(argv[2], NULL, 10);
    if (port <= 0 || port > 65535) return 2;
    nbt::kombinav::KombiClient client("127.0.0.1", (uint16_t)port, 1200);
    std::string detail;
    if (strcmp(argv[1], "start") == 0) {
        std::vector<nbt::kombinav::Frame> replay;
        if (hudplus::g30::buildReplay(replay) &&
            client.send(replay, &detail) == nbt::kombinav::KombiClient::kOk) {
            printf("Acknowledged %u trial replay messages.\n", (unsigned)replay.size());
            return 0;
        }
    } else if (strcmp(argv[1], "stop") == 0 && hudplus::g30::cancelReplay(client, detail)) {
        puts("Acknowledged trial PiP detach and guidance cancellation.");
        return 0;
    }
    fprintf(stderr, "Trial %s failed: %s\n", argv[1], detail.c_str());
    return 4;
}
