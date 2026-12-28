// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "g30_hud_settings.hpp"
#include "g30_hud_vehicle.hpp"

extern "C" {
#include "mhud.h"
}

int main() {
    static const struct {
        int mode35up;
        const char* label;
        bool sport;
    } cases[] = {
        {1, "SPORT", true}, {2, "SPORT+", true}, {3, "SPORT IND", true},
        {4, "COMFORT", false}, {7, "ECO PRO", false}, {9, "ECO IND", false}
    };
    G30HudSettings settings;
    settings.sportOnly = true;
    for (unsigned i = 0; i < sizeof cases / sizeof cases[0]; ++i) {
        const int code = hudplus::g30::snapshotMode(cases[i].mode35up, -1);
        const G30CdsSnapshot snapshot = { 1, 2, 3200, 3, code, 0, 1, 1 };
        hudplus::g30::VehicleSample sample;
        assert(hudplus::g30::decodeVehicle(snapshot, sample));
        assert(sample.rpm == 3200 && sample.gear == 'P');
        assert(strcmp(sample.mode, cases[i].label) == 0);
        assert(settings.allowsMode(sample.mode) == cases[i].sport);
        printf("mode35up %d -> %s, Sport-only %s\n", cases[i].mode35up, sample.mode,
               cases[i].sport ? "shows" : "hides");
    }
    assert(hudplus::g30::snapshotMode(4, 4) == 3);
    assert(hudplus::g30::snapshotMode(-1, 4) == 4);
    assert(hudplus::g30::snapshotMode(63, 3) == 3);
    assert(hudplus::g30::snapshotMode(15, -1) == -1);
    assert(hudplus::g30::snapshotMode(-1, 0x100) == -1);

    static struct bmp baseline, withI, withN;
    for (int minimal = 0; minimal <= 1; ++minimal) {
        mh_f30_frame(&baseline, 3200, 'P', "SPORT ", 0, minimal, 0, 8000);
        mh_f30_frame(&withI, 3200, 'P', "SPORT I", 0, minimal, 0, 8000);
        mh_f30_frame(&withN, 3200, 'P', "SPORT N", 0, minimal, 0, 8000);
        const unsigned bytes = baseline.w * baseline.h * sizeof baseline.px[0];
        assert(memcmp(baseline.px, withI.px, bytes));
        assert(memcmp(baseline.px, withN.px, bytes));
        assert(memcmp(withI.px, withN.px, bytes));
    }
    return 0;
}
