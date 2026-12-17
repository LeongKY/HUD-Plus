// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Included after the reference DisplaySink and QNX Screen implementation.
extern "C" {
#include "mhud.h"
}

static bool renderTrialFrame(uint8_t* backing, int stride, uint16_t sequence, int rpm, char gear) {
    if (!backing || stride < cp::hg::kBackingWidth * 4) return false;
    static struct bmp image;
    bmp_init(&image, 250, 116, 0);
    mh_frame(&image, rpm, gear, "");
    for (int y = 0; y < cp::hg::kBackingHeight; ++y) {
        memset(backing + (size_t)y * stride, 0, cp::hg::kBackingWidth * 4);
    }
    if (!cp::hg::encodeG30MetadataBgra(backing, sequence, cp::hg::META_HUD_MAP)) return false;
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

#ifndef HUDPLUS_G30_PREVIEW_ONLY
static int runTrial(int rpm, char gear) {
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
    VlanAliasLease alias;
    DisplaySinkClient sink;
    SecondaryScreenOutput screen;
    if (!screen.probeSecondaryDisplay(log) || !alias.acquire(log) ||
        !sink.open("160.48.199.96", "160.48.199.120", log) ||
        sink.sink().kind != cp::hg::SINK_HUD || !screen.open(log)) {
        fprintf(stderr, "Could not open the G30 windshield sink. See %s.\n", log);
        return 3;
    }
    const int64_t deadline = mono_ms() + 12000;
    for (unsigned posts = 0; !g_quit && posts < 48 && mono_ms() < deadline; ) {
        bool switched = false;
        if (!sink.pump(switched, log) || sink.sink().kind != cp::hg::SINK_HUD ||
            !screen.present((uint16_t)(0x5679u + posts), rpm, gear, log)) {
            fprintf(stderr, "Windshield sink or frame posting failed after %u posts. See %s.\n", posts, log);
            return 4;
        }
        if (++posts == 1) {
            puts("First frame posted. Check the windshield during the 12-second test.");
            fflush(stdout);
        }
        sleep_ms(250);
    }
    puts("Trial finished. Screen posting alone does not establish windshield visibility.");
    return 0;
}
#endif

int main(int argc, char** argv) {
    bool preview = argc == 5 && strcmp(argv[1], "--preview") == 0;
    bool live = argc == 4 && strcmp(argv[1], "--parked-no-route") == 0;
    char* end = 0;
    long rpm = (preview || live) ? strtol(argv[2], &end, 10) : -1;
    if (rpm < 0 || rpm > 8000 || end == argv[2] || *end ||
        strlen(argv[3]) != 1 || !strchr("123456789PRND", argv[3][0])) {
        fprintf(stderr, "Usage: hudplus-g30-trial --parked-no-route RPM GEAR\n"
                        "   or: hudplus-g30-trial --preview RPM GEAR OUTPUT.ppm\n");
        return 2;
    }
    if (preview) {
        const int stride = cp::hg::kBackingWidth * 4;
        std::vector<uint8_t> pixels((size_t)stride * cp::hg::kBackingHeight);
        return renderTrialFrame(&pixels[0], stride, 0x5679u, (int)rpm, argv[3][0]) &&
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
    return runTrial((int)rpm, argv[3][0]);
#endif
}
