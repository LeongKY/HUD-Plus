// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#ifndef HUDPLUS_G30_HUD_VEHICLE_HPP
#define HUDPLUS_G30_HUD_VEHICLE_HPP

#include <stdio.h>
#include <signal.h>

#include "hudplus_plugin_ids.h"
#include "g30_cds_snapshot.h"
#include "g30_hud_modes.hpp"

namespace hudplus {
namespace g30 {

struct VehicleSample {
    int rpm;
    char gear;
    const char* mode;
    int dayNight;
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

inline bool readSnapshot(const char* path, G30CdsSnapshot& snapshot) {
    FILE* file = fopen(path, "r");
    if (!file) return false;
    const bool complete = fread(&snapshot, sizeof snapshot, 1, file) == 1;
    fclose(file);
    return complete && snapshot.begin && snapshot.begin == snapshot.end &&
           snapshot.publisher > 1 && kill(snapshot.publisher, 0) == 0;
}

inline bool decodeVehicle(const G30CdsSnapshot& snapshot, VehicleSample& sample) {
    if (snapshot.rpm < 0 || snapshot.rpm > 9999) return false;
    const char gear = gearLabel(snapshot.gear);
    const char* mode = modeLabel(snapshot.mode);
    if (!gear || !*mode) return false;
    sample.rpm = snapshot.rpm;
    sample.gear = gear;
    sample.mode = mode;
    sample.dayNight = snapshot.dayNight;
    return true;
}

inline bool readVehicle(const char* path, VehicleSample& sample) {
    G30CdsSnapshot snapshot;
    return readSnapshot(path, snapshot) && decodeVehicle(snapshot, sample);
}

inline bool idleGuidance(const G30CdsSnapshot& snapshot) {
    return snapshot.guidance == 0;
}

class IdleGate {
public:
    IdleGate() : idleSince_(-1) {}
    bool ready(long long now, bool safe) {
        if (!safe) {
            idleSince_ = -1;
            return false;
        }
        if (idleSince_ < 0) idleSince_ = now;
        return now - idleSince_ >= 3000;
    }
private:
    long long idleSince_;
};

}
}
#endif
