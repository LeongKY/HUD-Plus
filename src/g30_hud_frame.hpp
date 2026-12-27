// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#ifndef HUDPLUS_G30_HUD_FRAME_HPP
#define HUDPLUS_G30_HUD_FRAME_HPP

#include <string.h>
#include "hg_kombi.hpp"
#include "hg_render.hpp"
#include "hudplus_plugin_ids.h"
#include "g30_hud_settings.hpp"

extern "C" {
#include "mhud.h"
}

static bool renderTrialFrame(uint8_t* backing, int stride, uint16_t sequence, int rpm, char gear,
                             const char* mode, const G30HudAppearance* appearance = 0) {
    if (!backing || stride < cp::hg::kBackingWidth * 4) return false;
    for (int y = 0; y < cp::hg::kBackingHeight; ++y) {
        memset(backing + (size_t)y * stride, 0, cp::hg::kBackingWidth * 4);
    }
    if (!cp::hg::encodeG30MetadataBgra(backing, sequence, cp::hg::META_HUD_MAP)) return false;
    if (rpm < 0) return true;
    static struct bmp image;
    const G30HudAppearance standard = { 0, 0, 0, SLP_REV_MAX_DEFAULT };
    const G30HudAppearance& look = appearance ? *appearance : standard;
    mh_f30_frame(&image, rpm, gear, mode, look.night, look.minimal, look.shiftStage, look.rpmMax);
    const int top = (cp::hg::kHudSinkHeight - image.h) / 2;
    const int left = (cp::hg::kHudSinkWidth - image.w) / 2;
    for (int y = 0; y < image.h; ++y) {
        uint8_t* row = backing + (size_t)(y + top + cp::hg::kContentY) * stride + left * 4;
        for (int x = 0; x < image.w; ++x) {
            uint32_t pixel = image.px[y * image.w + x];
            row[x * 4] = (uint8_t)pixel;
            row[x * 4 + 1] = (uint8_t)(pixel >> 8);
            row[x * 4 + 2] = (uint8_t)(pixel >> 16);
            row[x * 4 + 3] = (uint8_t)(pixel >> 24);
        }
    }
    return true;
}

#endif
