// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Included after the reference DisplaySink and QNX Screen implementation.
#include "g30_hud_frame.hpp"

#ifndef HUDPLUS_G30_PREVIEW_ONLY
#include "g30_hud_guidance.hpp"
#include "g30_hud_vehicle.hpp"

static int postParkedFrames(DisplaySinkClient& sink, SecondaryScreenOutput& screen,
                            hudplus::g30::VehicleSample sample, bool live, const char* log) {
    const int64_t sinkDeadline = mono_ms() + 8000;
    while (!g_quit && sink.sink().kind != cp::hg::SINK_HUD && mono_ms() < sinkDeadline) {
        bool switched = false;
        if (!sink.pump(switched, log)) return 4;
        sleep_ms(50);
    }
    if (g_quit) return 130;
    if (sink.sink().kind != cp::hg::SINK_HUD || !screen.open(log)) {
        fprintf(stderr, "Did not receive the windshield sink. See %s.\n", log);
        return 4;
    }

    const int64_t deadline = mono_ms() + 25000;
    unsigned posts = 0;
    int failure = 0;
    int previousRpm = -1;
    char previousGear = 0;
    const char* previousMode = "";
    while (!g_quit && mono_ms() < deadline) {
        bool switched = false;
        if (live && !hudplus::g30::readVehicle(G30_CDS_PATH, sample)) {
            fprintf(stderr, "Live vehicle data became unavailable. Ending the HUD trial.\n");
            failure = 5;
            break;
        }
        if (!sink.pump(switched, log) || sink.sink().kind != cp::hg::SINK_HUD ||
            !screen.present((uint16_t)(0x5679u + posts), sample.rpm, sample.gear, sample.mode, log)) {
            fprintf(stderr, "Windshield sink or frame posting failed after %u posts. See %s.\n", posts, log);
            failure = 5;
            break;
        }
        if (++posts == 1) {
            puts("First frame posted. Check the windshield during the 25-second test.");
            fflush(stdout);
        }
        if (live && (sample.gear != previousGear || strcmp(sample.mode, previousMode) != 0 ||
                     previousRpm < 0 || abs(sample.rpm - previousRpm) >= 100)) {
            printf("Live CDS: %d RPM, gear %c, mode %s\n", sample.rpm, sample.gear, sample.mode);
            previousRpm = sample.rpm;
            previousGear = sample.gear;
            previousMode = sample.mode;
        }
        sleep_ms(250);
    }
    printf("Posted %u windshield frames.\n", posts);
    if (posts) {
        unsigned cleared = 0;
        while (cleared < 4) {
            bool switched = false;
            if (!sink.pump(switched, log) || sink.sink().kind != cp::hg::SINK_HUD ||
                !screen.present((uint16_t)(0x5679u + posts + cleared), -1, sample.gear, sample.mode, log)) break;
            ++cleared;
            sleep_ms(100);
        }
        printf("Posted %u transparent shutdown frames.\n", cleared);
    }
    return g_quit ? 130 : failure ? failure : posts ? 0 : 5;
}

static int runTrial(hudplus::g30::VehicleSample sample, bool live) {
    const char* log = "/dev/shmem/hudplus-g30-trial.log";
    struct utsname unit;
    if (uname(&unit) != 0 || strcmp(unit.nodename, "hu-omap") != 0) {
        fprintf(stderr, "Run the parked trial on the G30 NBT Evo hu-omap node.\n");
        return 2;
    }
    if (pid_is_alive(read_pid_file(CP_HG_PID_PATH))) {
        fprintf(stderr, "Stop the CarPlay High-Guidance daemon before the parked trial.\n");
        return 2;
    }
    if (live && !hudplus::g30::readVehicle(G30_CDS_PATH, sample)) {
        fprintf(stderr, "No live RPM, gear or mode snapshot from the HUD Plus G30 data plugin. Start iDrive and try again.\n");
        return 7;
    }
    VlanAliasLease alias;
    DisplaySinkClient sink;
    SecondaryScreenOutput screen;
    if (!screen.probeSecondaryDisplay(log) || !alias.acquire(log) ||
        !sink.open("160.48.199.96", "160.48.199.120", log) ||
        (sink.sink().kind != cp::hg::SINK_HUD && sink.sink().kind != cp::hg::SINK_CLUSTER)) {
        fprintf(stderr, "Could not open the G30 display sink. See %s.\n", log);
        return 3;
    }
    if (g_quit) return 130;

    nbt::kombinav::KombiClient client("160.48.199.96", 30502, 1200);
    std::vector<nbt::kombinav::Frame> replay;
    if (!hudplus::g30::buildReplay(replay)) {
        fprintf(stderr, "Could not prepare the NBT-AAD replay.\n");
        return 4;
    }
    std::string detail;
    std::vector<nbt::kombinav::Frame> request(1);
    const int64_t setupDeadline = mono_ms() + 30000;
    size_t sent = 0;
    bool attempted = false;
    while (sent < replay.size() && !g_quit && mono_ms() < setupDeadline) {
        request[0] = replay[sent];
        attempted = attempted || sent >= 2; // The first two calls only check and configure the resource.
        if (client.send(request, &detail) != nbt::kombinav::KombiClient::kOk) break;
        ++sent;
        bool switched = false;
        if (!sink.pump(switched, log)) {
            detail = "display sink disconnected";
            break;
        }
    }
    int result;
    if (sent == replay.size() && detail.empty() && !g_quit) {
        printf("Cluster acknowledged %u synthetic guidance messages.\n", (unsigned)sent);
        result = postParkedFrames(sink, screen, sample, live, log);
    } else {
        fprintf(stderr, "Replay stopped after %u messages (%s).\n", (unsigned)sent,
                g_quit ? "interrupted" : detail.empty() ? "setup timeout" : detail.c_str());
        result = g_quit ? 130 : 4;
    }
    if (attempted && !hudplus::g30::cancelReplay(client, detail)) {
        fprintf(stderr, "Cluster cleanup could not be confirmed (%s).\n", detail.c_str());
        return 6;
    }
    if (attempted) puts("Cluster acknowledged PiP detach and guidance cancellation.");
    return result;
}
#endif

int main(int argc, char** argv) {
    bool preview = (argc == 5 || argc == 6) && strcmp(argv[1], "--preview") == 0;
    bool parked = (argc == 4 || argc == 5) && strcmp(argv[1], "--parked-no-route") == 0;
    bool live = argc == 2 && strcmp(argv[1], "--live-parked-no-route") == 0;
    const char* mode = preview && argc == 6 ? argv[5] : parked && argc == 5 ? argv[4] : "SPORT";
    char* end = 0;
    long rpm = (preview || parked) ? strtol(argv[2], &end, 10) : -1;
    if (!live && (rpm < 0 || rpm > 8000 || end == argv[2] || *end ||
        strlen(argv[3]) != 1 || !strchr("123456789PRND", argv[3][0]) ||
        (strcmp(mode, "COMFORT") && strcmp(mode, "SPORT") &&
         strcmp(mode, "SPORT+") && strcmp(mode, "ECO PRO")))) {
        fprintf(stderr, "Usage: hudplus-g30-trial --live-parked-no-route\n"
                        "   or: hudplus-g30-trial --parked-no-route RPM GEAR [MODE]\n"
                        "   or: hudplus-g30-trial --preview RPM GEAR OUTPUT.ppm [MODE]\n"
                        "Modes: COMFORT, SPORT, SPORT+, ECO PRO. Default: SPORT.\n");
        return 2;
    }
    if (preview) {
        const int stride = cp::hg::kBackingWidth * 4;
        std::vector<uint8_t> pixels((size_t)stride * cp::hg::kBackingHeight);
        return renderTrialFrame(&pixels[0], stride, 0x5679u, (int)rpm, argv[3][0], mode) &&
               save_ppm_from_bgra(argv[4], &pixels[(size_t)stride * cp::hg::kContentY],
                                  cp::hg::kHudSinkWidth, cp::hg::kHudSinkHeight, stride) ? 0 : 1;
    }
#ifdef HUDPLUS_G30_PREVIEW_ONLY
    fprintf(stderr, "The parked trial needs the QNX build.\n");
    return 2;
#else
    signal(SIGTERM, on_quit_signal);
    signal(SIGINT, on_quit_signal);
    signal(SIGHUP, on_quit_signal);
    signal(SIGPIPE, SIG_IGN);
    signal(SIGALRM, on_alarm_watchdog);
    hudplus::g30::VehicleSample sample = { (int)rpm, live ? 'P' : argv[3][0], mode };
    return runTrial(sample, live);
#endif
}
