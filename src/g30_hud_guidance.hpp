// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Required Notice: Copyright (c) 2026 nanaisu - NBT-AAD (https://github.com/Sq00ky/Supra-iDrive6-Android-Auto)
#ifndef HUDPLUS_G30_HUD_GUIDANCE_HPP
#define HUDPLUS_G30_HUD_GUIDANCE_HPP

#include "kombi_client.hpp"
#include "hg_kombi.hpp"
#include "nbt-aad/presentation.hpp"

// Keep the exact NBT-AAD replay separate from the older CarPlay graph used for cleanup.
#define tmpl hudplus_aad_template
#include "nbt-aad/j29_graph_template.hpp"
#undef tmpl

namespace hudplus {
namespace g30 {

inline uint32_t factoryHandle() { return 0xC8u; }

inline bool buildReplay(std::vector<nbt::kombinav::Frame>& frames) {
    namespace native = kombi::pip::detail;
    namespace captured = nbt::kombinav::hudplus_aad_template;
    const uint32_t handle = factoryHandle();
    cp::hg::buildPipSetupFrames(handle, frames);
    for (size_t i = 0; i < captured::phase_b_count; ++i) {
        const captured::Frame& model = captured::phase_b[i];
        if (model.len < 4 || model.len > 512) return false;
        nbt::kombinav::Frame frame;
        frame.method = model.method;
        frame.body.assign(model.body, model.body + model.len);
        unsigned size = (unsigned)model.len;
        uint8_t* body = &frame.body[0];
        native::put32(body, handle);
        if (frame.method == 11 && size == 71 && body[8] == 7) {
            native::put32(body + 35, native::PipResourceId);
        }
        if (frame.method == 10 && size == 59 && body[8] == 34) {
            native::put32(body + 38, 0x408F4000); // NBT-AAD's 1,000 m high-guidance threshold.
            native::put32(body + 42, 0);
        }
        if (!native::clearManeuverArrow(frame.method, body, size, false) ||
            !native::clearNavigationLabels(frame.method, body, size)) return false;
        frame.body.resize(size);
        frames.push_back(frame);
    }
    return true;
}

inline bool cancelReplay(nbt::kombinav::KombiClient& client, std::string& detail, bool (*idle)() = 0) {
    if (idle && !idle()) return false;
    client.setTimeoutMs(650);
    std::vector<nbt::kombinav::Frame> frames;
    cp::hg::buildPipDetachFrames(factoryHandle(), frames);
    std::string detachError;
    const bool detached = !frames.empty() &&
        client.send(frames, &detachError) == nbt::kombinav::KombiClient::kOk;
    if (idle && !idle()) return false;
    const bool stopped = client.cancel(nbt::kombinav::Graph(factoryHandle(), 255), 0, 0, NULL, NULL, &detail);
    if (!detached) {
        detail = "PiP detach failed (" + detachError + ")" + (stopped ? "" : "; " + detail);
    }
    return stopped && detached;
}

} // namespace g30
} // namespace hudplus
#endif
