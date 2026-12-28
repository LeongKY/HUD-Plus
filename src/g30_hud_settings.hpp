// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#ifndef HUDPLUS_G30_HUD_SETTINGS_HPP
#define HUDPLUS_G30_HUD_SETTINGS_HPP

#include <stdio.h>
#include <string.h>
#include "hudplus_plugin_ids.h"

struct G30HudAppearance {
    int night, minimal, shiftStage, rpmMax;
};

struct G30HudSettings {
    bool sportOnly, minimal, shiftIndicator, nightMode;
    int shiftRpm, rpmMax;
    G30HudSettings() : sportOnly(false), minimal(false), shiftIndicator(true), nightMode(false),
                       shiftRpm(SLP_RPM_DEFAULT), rpmMax(SLP_REV_MAX_DEFAULT) {}

    bool allowsMode(const char* mode) const {
        return !sportOnly || strcmp(mode, "SPORT") == 0 || strcmp(mode, "SPORT+") == 0 ||
               strcmp(mode, "SPORT IND") == 0;
    }

    G30HudAppearance appearance(int rpm, int dayNight, unsigned shiftElapsedMs) const {
        const int remaining = shiftRpm - rpm;
        int stage = 0;
        if (shiftIndicator && !minimal && remaining <= 750) {
            stage = remaining <= 0 ? 4 - (shiftElapsedMs / 400u & 1u)
                                  : 4 - (remaining + 249) / 250;
        }
        G30HudAppearance result = { nightMode && dayNight == SLP_DAY_NIGHT_NIGHT, minimal, stage, rpmMax };
        return result;
    }
};

inline FILE* g30SettingFile(const char* dir, const char* name) {
    char path[256];
    const int length = snprintf(path, sizeof path, "%s/%s", dir, name);
    return length > 0 && length < (int)sizeof path ? fopen(path, "r") : 0;
}

inline bool g30SettingFlag(const char* dir, const char* name) {
    FILE* file = g30SettingFile(dir, name);
    if (!file) return false;
    fclose(file);
    return true;
}

inline int g30SettingRpm(const char* dir, const char* name, int fallback) {
    FILE* file = g30SettingFile(dir, name);
    if (!file) return fallback;
    int value;
    char extra;
    const bool valid = fscanf(file, "%5d %c", &value, &extra) == 1;
    fclose(file);
    return valid ? value : fallback;
}

inline G30HudSettings readG30HudSettings(const char* dir) {
    G30HudSettings settings;
    settings.sportOnly = g30SettingFlag(dir, SLP_F_SPORT);
    settings.minimal = g30SettingFlag(dir, SLP_F_MINIMAL_STYLE);
    settings.shiftIndicator = !g30SettingFlag(dir, SLP_F_SHIFT_INDICATOR_OFF);
    settings.nightMode = g30SettingFlag(dir, SLP_F_NIGHT);
    const int shift = g30SettingRpm(dir, SLP_F_RPM, SLP_RPM_DEFAULT);
    if (shift >= SLP_RPM_FIRST && shift < SLP_RPM_FIRST + SLP_RPM_N * SLP_RPM_STEP &&
        (shift - SLP_RPM_FIRST) % SLP_RPM_STEP == 0) settings.shiftRpm = shift;
    settings.rpmMax = slp_rev_max(g30SettingRpm(dir, SLP_F_REV_MAX, SLP_REV_MAX_DEFAULT));
    return settings;
}

#endif
