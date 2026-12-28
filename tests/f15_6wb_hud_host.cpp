// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Render the F15 artwork into the Bosch 6WB junction-view slot for HMIEmu.
#include <stdio.h>
#include <stdlib.h>

#include "g30_hud_settings.hpp"
#include "g30_hud_vehicle.hpp"

extern "C" {
#include "mhud.h"
}

static const int hudWidth = 250;
static const int hudHeight = 116;

int main(int argc, char **argv) {
    if (argc != 5) {
        fputs("Usage: f15_6wb_hud_host SNAPSHOT SETTINGS ELAPSED_MS OUTPUT_RGBA\n", stderr);
        return 2;
    }
    G30CdsSnapshot snapshot;
    hudplus::g30::VehicleSample sample;
    if (!hudplus::g30::readSnapshot(argv[1], snapshot) ||
        !hudplus::g30::decodeVehicle(snapshot, sample)) return 3;
    const G30HudSettings settings = readG30HudSettings(argv[2]);
    const bool visible = hudplus::g30::idleGuidance(snapshot) &&
                         g30SettingFlag(argv[2], SLP_F_ON) && settings.allowsMode(sample.mode);
    static unsigned char rgba[hudWidth * hudHeight * 4];
    if (visible) {
        static struct bmp artwork;
        const G30HudAppearance look = settings.appearance(sample.rpm, sample.dayNight, strtoul(argv[3], NULL, 10));
        if (look.minimal) {
            mh_f15_minimal_frame(&artwork, sample.gear, sample.mode, look.night);
        } else {
            mh_f15_frame(&artwork, sample.rpm, sample.gear, sample.mode, look.night, look.rpmMax);
            if (look.shiftStage) mh_f15_shift_light(&artwork, MH_F15_SHIFT_LIGHT_TOP, look.shiftStage);
        }
        // Fit both F15 styles into the measured 6WB slot with the same scale.
        const int width = artwork.w * hudHeight / artwork.h;
        const int left = (hudWidth - width) / 2;
        for (int y = 0; y < hudHeight; ++y) {
            for (int x = 0; x < width; ++x) {
                const unsigned pixel = artwork.px[(y * artwork.h / hudHeight) * artwork.w + x * artwork.w / width];
                unsigned char *out = rgba + (y * hudWidth + left + x) * 4;
                out[0] = pixel >> 16;
                out[1] = pixel >> 8;
                out[2] = pixel;
                out[3] = pixel >> 24;
            }
        }
        printf("RPM=%d gear=%c mode=%s minimal=%d night=%d shift-stage=%d range=%d guidance=idle\n",
               sample.rpm, sample.gear, sample.mode, look.minimal, look.night, look.shiftStage, look.rpmMax);
    } else {
        printf("Overlay suppressed. Guidance idle=%d\n", hudplus::g30::idleGuidance(snapshot));
    }
    FILE *out = fopen(argv[4], "wb");
    if (!out) return 4;
    const bool wrote = fwrite(rgba, 1, sizeof rgba, out) == sizeof rgba;
    const bool closed = fclose(out) == 0;
    return wrote && closed ? 0 : 4;
}
