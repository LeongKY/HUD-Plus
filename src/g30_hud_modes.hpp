// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#ifndef HUDPLUS_G30_HUD_MODES_HPP
#define HUDPLUS_G30_HUD_MODES_HPP

#include "hudplus_plugin_ids.h"

namespace hudplus {
namespace g30 {

// Keep existing snapshot codes for the modes also found in driving.mode.
enum { kSportIndividual = 0x100, kEcoIndividual = 0x101 };

inline int snapshotMode(int mode35up, int legacyMode) {
    // G-series driving.mode35up values reported in HUD Plus issue #10.
    switch (mode35up) {
    case 1: return 4; // Sport Standard
    case 2: return 5; // Sport Plus
    case 3: return kSportIndividual;
    case 4: return 3; // Comfort
    case 7: return 7; // Eco Pro
    case 9: return kEcoIndividual;
    default: return *slp_drive_mode_label(legacyMode) ? legacyMode : -1;
    }
}

inline const char* modeLabel(int code) {
    switch (code) {
    case kSportIndividual: return "SPORT IND";
    case kEcoIndividual: return "ECO IND";
    default: return slp_drive_mode_label(code);
    }
}

}
}

#endif
