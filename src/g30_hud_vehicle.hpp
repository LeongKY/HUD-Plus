// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#ifndef HUDPLUS_G30_HUD_VEHICLE_HPP
#define HUDPLUS_G30_HUD_VEHICLE_HPP

#include <stdio.h>
#include <signal.h>

#include "hudplus_plugin_ids.h"

namespace hudplus {
namespace g30 {

struct VehicleSample {
    int rpm;
    char gear;
    const char* mode;
};

inline char gearLabel(int raw) {
    switch (raw) {
    case 1: return 'N';
    case 2: return 'R';
    case 3: return 'P';
    case 4: return 'D';
    default: return raw >= 5 && raw <= 13 ? '1' + raw - 5 : 0;
    }
}

inline bool readVehicle(const char* path, VehicleSample& sample) {
    FILE* file = fopen(path, "r");
    if (!file) return false;
    int publisher, rpm, gearCode, modeCode;
    char extra;
    const int fields = fscanf(file, "%9d %5d %3d %3d %c", &publisher, &rpm, &gearCode, &modeCode, &extra);
    fclose(file);
    if (fields != 4 || publisher <= 1 || kill(publisher, 0) != 0 || rpm < 0 || rpm > 9999) return false;
    const char gear = gearLabel(gearCode);
    const char* mode = slp_drive_mode_label(modeCode);
    if (!gear || !*mode) return false;
    sample.rpm = rpm;
    sample.gear = gear;
    sample.mode = mode;
    return true;
}

}
}
#endif
