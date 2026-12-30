/* SPDX-License-Identifier: MIT */
/* Included only in the temporary F-series 6WB worker. */
#include "auto6wb.h"
enum { TRIAL_6WB_FRAME = 0x10, TRIAL_6WB_SLOT = 0x13 };

static int trial_6wb_parked(struct sl_car *car)
{
    char state[192], marker[2];
    int connecting;
    if (g_stop || g_foreign || (g_hud && dsi_host_of(HUD_KEY) != g_hud) || route_active() || f15_aa_session(&connecting) ||
        read_small("/dev/shmem/nbt-aad-kombi-nav.shown", marker, sizeof marker) >= 0 ||
        read_small(SLP_CAR, state, sizeof state) <= 0)
        return 0;
    sl_car_parse(car, state);
    return car->v[2] == 3 && car->v[4] == 0 && car->v[6] == 0;
}

static int trial_6wb_size(u8 handle, unsigned *size)
{
    const u8 payload[3] = { 0, handle, 1 };
    unsigned length;
    for (length = 2; length <= 3 && !g_stop; ++length) {
        u32 sent, i;
        g_scan_on = 0;
        g_scan_n = 0;
        SL_BARRIER();
        g_scan_on = 1;
        if (dsi_send_tx(g_hud, 0x82, hud_instance, 0xC04, HUD_OP_CALL, payload, length, 0))
            continue;
        sent = now_us();
        while (now_us() - sent < 550000u && !g_stop) {
            for (i = 0; i < g_scan_n && i < SCAN_MAX; ++i) {
                const struct scan_ans *answer = &g_scan[i];
                if (answer->inst == hud_instance && answer->op == HUD_OP_RESULTACK &&
                    (answer->len == 6 || answer->len == 7) &&
                    answer->p[0] == 0 && answer->p[1] == handle) {
                    unsigned offset = answer->len - 4;
                    unsigned w = answer->p[offset] * 256u + answer->p[offset + 1];
                    unsigned h = answer->p[offset + 2] * 256u + answer->p[offset + 3];
                    g_scan_on = 0;
                    OUTF("6WB size 82/%02x handle 0x%02x: %u x %u (%u-byte reply)\n",
                         (unsigned)hud_instance, (unsigned)handle, w, h, (unsigned)answer->len);
                    size[0] = w;
                    size[1] = h;
                    return 1;
                }
            }
            usleep(20000);
        }
    }
    g_scan_on = 0;
    OUTF("6WB size 82/%02x handle 0x%02x: no usable reply\n", (unsigned)hud_instance, (unsigned)handle);
    return 0;
}

static int trial_6wb_surface(u8 handle, int visibility)
{
    struct hud_call call;
    if (visibility < 0)
        hud_remove_all(&call, TRIAL_6WB_SLOT);
    else
        hud_vis(&call, handle, visibility);
    note_sent(&call);
    if (!dsi_up() || dsi_host_of(HUD_KEY) != g_hud || dsi_send_tx(g_hud, 0x82, hud_instance, call.fkt, HUD_OP_CALL, call.p, call.n, 0))
        return 0;
    usleep(65000);
    return 1;
}

static int run_6wb_layout_trial(void)
{
    struct sl_car car;
    const int minimal = (int)env_num("HUDPLUS_6WB_MINIMAL", 0, 0, 1);
    const u32 duration = env_num("HUDPLUS_6WB_SECONDS", 25, 10, 45) * 1000000u;
    u32 start, previous_frame = 0;
    int drew = 0, touched = 0, failed = 0, result = 4, previous_rpm = -1, previous_mode = -1;
    if (!trial_6wb_parked(&car)) {
        out("6WB trial needs HUD Plus car data showing Park, 0 km/h and idle BMW guidance. Disconnect the phone.\n");
        return 3;
    }
    if (start_client(0)) return 3;
    {
        unsigned sizes[2][4][2] = {{{0}}};
        u16 hosts[2];
        unsigned i, j;
        int choice;
        /* Allow both registry entries to arrive before querying either. */
        start = now_us();
        while (!g_stop && now_us() - start < 3000000u &&
               (!dsi_host_of(0x8200) || !dsi_host_of(0x8202)))
            usleep(20000);
        g_veh = dsi_host_of(VEH_KEY);
        for (i = 0; i < 2; ++i) {
            hud_instance = (u8)(2 * i);
            hosts[i] = g_hud = dsi_host_of(HUD_KEY);
            OUTF("6WB registry 82/%02x device %04x\n", (unsigned)hud_instance, (unsigned)g_hud);
            if (!g_hud) continue;
            for (j = 0; j < 4; ++j) {
                if (!trial_6wb_parked(&car)) goto finish;
                trial_6wb_size(auto6wb_handles[j], sizes[i][j]);
            }
        }
        choice = auto6wb_select(sizes);
        if (choice < 0) {
            out(choice == -2 ? "Both HUD layouts match. No artwork sent.\n" :
                               "No matching HUD layout. No artwork sent.\n");
            goto finish;
        }
        hud_instance = (u8)choice;
        g_hud = hosts[choice / 2];
        if (!hud_is_free("6WB parked layout trial") ||
            hosts[0] != dsi_host_of(0x8200) || hosts[1] != dsi_host_of(0x8202) ||
            !trial_6wb_parked(&car)) goto finish;
        OUTF("6WB selected 82/%02x device %04x\n", (unsigned)hud_instance, (unsigned)g_hud);
    }
    g_bmp_hdr[0] = 0x81;
    g_bmp_hdr[3] = 0;
    g_bmp_fmt = BMPF_ABGR32;
    g_bmp_rowsplit = 1;
    g_bmp_seg = 200;
    g_bmp_gap = 35;
    g_bmp_log_segments = 1;
    start = now_us();
    while (now_us() - start < duration && trial_6wb_parked(&car)) {
        const int rpm = g_bc_rpm;
        const int raw_mode = car.v[0];
        const char *mode = slp_drive_mode_label(raw_mode);
        if (!g_bc_seq || now_us() - g_bc_us > 1500000u || rpm < 0 || rpm > 9999 || !*mode) {
            if (touched) break;
            usleep(100000);
            continue;
        }
        if (drew && (now_us() - previous_frame < 1100000u ||
                     ((rpm - previous_rpm < 75 && previous_rpm - rpm < 75) && raw_mode == previous_mode))) {
            usleep(100000);
            continue;
        }
        if (!touched) {
            touched = 1;
            if (!trial_6wb_surface(TRIAL_6WB_FRAME, 1) || !trial_6wb_parked(&car) ||
                !trial_6wb_surface(TRIAL_6WB_SLOT, 1)) {
                failed = 1;
                break;
            }
        }
        if (!trial_6wb_parked(&car))
            break;
        if (!trial_6wb_surface(TRIAL_6WB_SLOT, -1)) {
            failed = 1;
            break;
        }
        mh_f30_frame(&g_bmp, rpm, 'P', mode, car.v[SLP_CAR_DAY_NIGHT] == SLP_DAY_NIGHT_NIGHT,
                     minimal, 0, SLP_REV_MAX_DEFAULT);
        if (hud_bitmap(TRIAL_6WB_SLOT, &g_bmp, 300, 0) != HUD_OP_RESULTACK) {
            failed = 1;
            break;
        }
        OUTF("6WB auto layout: %d RPM, P, %s, %s, navigation idle\n", rpm, mode,
             minimal ? "Minimal" : "Rev band");
        drew = 1;
        previous_frame = now_us();
        previous_rpm = rpm;
        previous_mode = raw_mode;
    }
    if (touched && !g_foreign) {
        int cleaned = trial_6wb_surface(TRIAL_6WB_SLOT, 0);
        cleaned &= trial_6wb_surface(TRIAL_6WB_SLOT, -1);
        cleaned &= trial_6wb_surface(TRIAL_6WB_FRAME, 0);
        if (!cleaned) {
            out("6WB cleanup messages could not all be sent. Reboot iDrive while parked if the overlay remains.\n");
            goto finish;
        }
    }
    if (failed) out("6WB trial stopped during a display update. See the last acknowledgements above.\n");
    else if (drew) result = 0;
    else out("6WB trial ended without a confirmed bitmap. Check vehicle data and acknowledgements above.\n");
finish:
    dsi_stop();
    return result;
}
