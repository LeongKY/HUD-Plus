// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Included after the reference DisplaySink and QNX Screen implementation.
#include "g30_hud_frame.hpp"

#ifndef HUDPLUS_G30_PREVIEW_ONLY
#include "g30_hud_guidance.hpp"
#include "g30_hud_vehicle.hpp"

enum RunMode { kSample, kLiveParked, kAutomatic };

static bool phoneGuidanceOwnsDisplay() {
    if (file_exists("/dev/shmem/nbt-aad-kombi-nav.shown") ||
        file_exists("/dev/shmem/aa-cluster.active")) return true;
    const long owner = read_pid_file(CP_HG_ALIAS_PATH);
    if (owner != (long)getpid() && pid_is_alive(owner)) return true;
    const bool carPlayRunning = pid_is_alive(read_pid_file(CP_HG_PID_PATH));
    FILE* file = fopen(CP_HG_STATE_PATH, "rb");
    if (!file) return carPlayRunning;
    cp_hg_state_t state;
    const bool complete = fread(&state, sizeof state, 1, file) == 1;
    fclose(file);
    const bool valid = complete && state.magic == CP_HG_STATE_MAGIC && state.version == CP_HG_STATE_VERSION &&
                       state.seq_begin && state.seq_begin == state.seq_end && pid_is_alive(state.owner_pid);
    return valid ? state.active != CP_HG_ACTIVE_NONE : carPlayRunning;
}

static bool guidanceIdle() {
    G30CdsSnapshot snapshot;
    return hudplus::g30::readSnapshot(G30_CDS_PATH, snapshot) && hudplus::g30::idleGuidance(snapshot) &&
           !phoneGuidanceOwnsDisplay();
}

static bool noKnownGuidance() {
    G30CdsSnapshot snapshot;
    return !phoneGuidanceOwnsDisplay() &&
           (!hudplus::g30::readSnapshot(G30_CDS_PATH, snapshot) || snapshot.guidance <= 0);
}

static pid_t serviceParent;

static bool automaticEnabled() {
    return (!serviceParent || getppid() == serviceParent) &&
           file_exists(G30_AUTO_PATH) && !file_exists(G30_PAUSE_PATH);
}

static bool sessionAllowed(RunMode mode) {
    if (g_quit) return false;
    if (mode == kSample) return noKnownGuidance();
    return guidanceIdle() && (mode != kAutomatic || automaticEnabled());
}

static int postFrames(DisplaySinkClient& sink, SecondaryScreenOutput& screen,
                      hudplus::g30::VehicleSample sample, RunMode mode, const char* log) {
    const int64_t sinkDeadline = mono_ms() + 8000;
    while (sessionAllowed(mode) && sink.sink().kind != cp::hg::SINK_HUD && mono_ms() < sinkDeadline) {
        bool switched = false;
        if (!sink.pump(switched, log)) return 4;
        sleep_ms(50);
    }
    if (!sessionAllowed(mode)) return g_quit ? 130 : 0;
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
    G30HudSettings settings;
    int64_t nextSettings = 0;
    int64_t shiftSince = 0;
    while (sessionAllowed(mode) && (mode == kAutomatic || mono_ms() < deadline)) {
        bool switched = false;
        if (mode != kSample && !hudplus::g30::readVehicle(G30_CDS_PATH, sample)) {
            fprintf(stderr, "Live vehicle data became unavailable. Releasing the HUD.\n");
            failure = 5;
            break;
        }
        const int64_t now = mono_ms();
        if (mode != kSample && now >= nextSettings) {
            const G30HudSettings updated = readG30HudSettings(G30_INSTALL_DIR);
            if (updated.shiftRpm != settings.shiftRpm || updated.shiftIndicator != settings.shiftIndicator ||
                updated.minimal != settings.minimal) shiftSince = 0;
            settings = updated;
            nextSettings = now + 1000;
        }
        if (!settings.allowsMode(sample.mode)) break;
        if (sample.rpm < settings.shiftRpm) shiftSince = 0;
        else if (!shiftSince) shiftSince = now;
        const G30HudAppearance appearance = settings.appearance(sample.rpm, sample.dayNight,
                                                                shiftSince ? (unsigned)(now - shiftSince) : 0);
        if (!sink.pump(switched, log) || sink.sink().kind != cp::hg::SINK_HUD ||
            !screen.present((uint16_t)(0x5679u + posts), sample.rpm, sample.gear, sample.mode,
                            mode == kSample ? 0 : &appearance, log)) {
            fprintf(stderr, "Windshield sink or frame posting failed after %u posts. See %s.\n", posts, log);
            failure = 5;
            break;
        }
        if (++posts == 1) {
            puts(mode == kAutomatic ? "Automatic HUD is displaying live vehicle data." :
                                     "First frame posted. Check the windshield during the 25-second test.");
            fflush(stdout);
        }
        if (mode == kLiveParked && (sample.gear != previousGear || strcmp(sample.mode, previousMode) != 0 ||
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
            if (!(mode == kSample ? noKnownGuidance() : guidanceIdle())) break;
            bool switched = false;
            if (!sink.pump(switched, log) || sink.sink().kind != cp::hg::SINK_HUD ||
                !screen.present((uint16_t)(0x5679u + posts + cleared), -1, sample.gear, sample.mode, 0, log)) break;
            ++cleared;
            sleep_ms(100);
        }
        printf("Posted %u transparent shutdown frames.\n", cleared);
    }
    return g_quit ? 130 : failure ? failure : posts ? 0 : 5;
}

static int runSession(hudplus::g30::VehicleSample sample, RunMode mode, const char* log) {
    if (!sessionAllowed(mode)) return g_quit ? 130 : 0;
    VlanAliasLease alias;
    DisplaySinkClient sink;
    SecondaryScreenOutput screen;
    if (!screen.probeSecondaryDisplay(log) || !alias.acquire(log) ||
        !sink.open("160.48.199.96", "160.48.199.120", log) ||
        (sink.sink().kind != cp::hg::SINK_HUD && sink.sink().kind != cp::hg::SINK_CLUSTER)) {
        fprintf(stderr, "Could not open the G30 display sink. See %s.\n", log);
        return 3;
    }
    if (!sessionAllowed(mode)) return g_quit ? 130 : 0;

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
    while (sent < replay.size() && sessionAllowed(mode) && mono_ms() < setupDeadline) {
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
    if (sent == replay.size() && detail.empty() && sessionAllowed(mode)) {
        printf("Cluster acknowledged %u synthetic guidance messages.\n", (unsigned)sent);
        result = postFrames(sink, screen, sample, mode, log);
    } else {
        fprintf(stderr, "Replay stopped after %u messages (%s).\n", (unsigned)sent,
                g_quit ? "interrupted" : detail.empty() ? "setup timeout" : detail.c_str());
        result = g_quit ? 130 : 4;
    }
    if (!attempted) return result;
    // An active route may use the same factory handle. Release our producer without writing to it.
    bool (*idle)() = mode == kSample ? noKnownGuidance : guidanceIdle;
    if (!idle()) {
        puts("Yielded the display to navigation or unknown guidance state.");
        return result;
    }
    if (!hudplus::g30::cancelReplay(client, detail, idle)) {
        if (!idle()) {
            puts("Yielded the display during cleanup.");
            return result;
        }
        fprintf(stderr, "Cluster cleanup could not be confirmed (%s).\n", detail.c_str());
        return 6;
    }
    puts("Cluster acknowledged PiP detach and guidance cancellation.");
    return result;
}

class DisplayLock {
public:
    DisplayLock() : fd_(open(G30_LOCK_PATH, O_RDWR | O_CREAT, 0666)) {}
    ~DisplayLock() { if (fd_ >= 0) close(fd_); }
    bool acquire() {
        if (fd_ < 0) return false;
        struct flock lock;
        memset(&lock, 0, sizeof lock);
        lock.l_type = F_WRLCK;
        lock.l_whence = SEEK_SET;
        return fcntl(fd_, F_SETLK, &lock) == 0;
    }
private:
    int fd_;
};

static int runAutomatic() {
    serviceParent = getppid();
    if (serviceParent <= 1 || !automaticEnabled()) return 2;
    if (!write_pid_file(G30_SERVICE_PID, (long)getpid())) return 2;
    setvbuf(stdout, NULL, _IOLBF, 0);
    puts("Automatic G30 HUD started. Waiting for live CDS data and idle navigation.");
    hudplus::g30::IdleGate idle;
    bool cleanupFailed = false;
    int64_t retryAt = 0;
    G30HudSettings settings;
    int64_t nextSettings = 0;
    while (!g_quit && automaticEnabled()) {
        hudplus::g30::VehicleSample sample;
        const int64_t now = mono_ms();
        if (now >= nextSettings) {
            settings = readG30HudSettings(G30_INSTALL_DIR);
            nextSettings = now + 1000;
        }
        const bool ready = guidanceIdle() && hudplus::g30::readVehicle(G30_CDS_PATH, sample) &&
                           settings.allowsMode(sample.mode);
        if (!cleanupFailed && idle.ready(now, ready) && now >= retryAt) {
            const int result = runSession(sample, kAutomatic, G30_SERVICE_LOG);
            cleanupFailed = result == 6;
            if (result > 0) retryAt = mono_ms() + 10000;
            idle.ready(mono_ms(), false);
        }
        sleep_ms(250);
    }
    unlink(G30_SERVICE_PID);
    return 0;
}
#endif

int main(int argc, char** argv) {
    bool preview = (argc == 5 || argc == 6) && strcmp(argv[1], "--preview") == 0;
    bool parked = (argc == 4 || argc == 5) && strcmp(argv[1], "--parked-no-route") == 0;
    bool live = argc == 2 && strcmp(argv[1], "--live-parked-no-route") == 0;
    bool automatic = argc == 2 && strcmp(argv[1], "--live-service") == 0;
    const char* mode = preview && argc == 6 ? argv[5] : parked && argc == 5 ? argv[4] : "SPORT";
    char* end = 0;
    long rpm = (preview || parked) ? strtol(argv[2], &end, 10) : -1;
    if (!live && !automatic && (rpm < 0 || rpm > 8000 || end == argv[2] || *end ||
        strlen(argv[3]) != 1 || !strchr("123456789PRND", argv[3][0]) ||
        (strcmp(mode, "COMFORT") && strcmp(mode, "SPORT") &&
         strcmp(mode, "SPORT+") && strcmp(mode, "ECO PRO") &&
         strcmp(mode, "SPORT IND") && strcmp(mode, "ECO IND")))) {
        fprintf(stderr, "Usage: hudplus-g30-trial --live-parked-no-route\n"
                        "   or: hudplus-g30-trial --parked-no-route RPM GEAR [MODE]\n"
                        "   or: hudplus-g30-trial --preview RPM GEAR OUTPUT.ppm [MODE]\n"
                        "Modes: COMFORT, SPORT, SPORT+, SPORT IND, ECO PRO, ECO IND. Default: SPORT.\n");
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
    struct utsname unit;
    if (uname(&unit) != 0 || strcmp(unit.nodename, "hu-omap") != 0) {
        fprintf(stderr, "Run HUD Plus on the G30 NBT Evo hu-omap node.\n");
        return 2;
    }
    DisplayLock lock;
    if (!lock.acquire()) {
        fprintf(stderr, "The G30 HUD display lock is unavailable. Stop the automatic HUD before a manual trial.\n");
        return 2;
    }
    if (automatic) return runAutomatic();
    hudplus::g30::VehicleSample sample = { (int)rpm, live ? 'P' : argv[3][0], mode, 0 };
    const RunMode runMode = live ? kLiveParked : kSample;
    if (!sessionAllowed(runMode) || (live && !hudplus::g30::readVehicle(G30_CDS_PATH, sample))) {
        fprintf(stderr, "The HUD is busy or live data with idle guidance is unavailable.\n");
        return 7;
    }
    return runSession(sample, runMode, "/dev/shmem/hudplus-g30-trial.log");
#endif
}
