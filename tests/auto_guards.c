/* Host fixture for the actual temporary-worker control flow. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "mhud.h"
#include "gate.h"
#include "hudplus_plugin_ids.h"

#define OUTF(...) printf(__VA_ARGS__)
#define out(text) fputs(text, stdout)
#define SL_BARRIER() ((void)0)
#define VEH_KEY 0x0500
static u8 hud_instance=2;
static u16 g_veh;
#define HUD_KEY (0x8200 | hud_instance)
#define SCAN_MAX 8
static int g_stop, g_foreign, g_bmp_seg, g_bmp_log_segments;
static unsigned g_bmp_gap, g_scan_n, g_scan_on, g_bc_seq = 1, g_bc_us;
static int g_bc_rpm = 3200;
static u16 g_hud = 0;
static u8 g_bmp_hdr[4];
static struct bmp g_bmp;
static struct scan_ans { u8 inst, op, len, p[8]; } g_scan[SCAN_MAX];
static unsigned ticks;
static int scenario, writes, bitmaps;
static unsigned now_us(void) { return ticks; }
static void usleep(unsigned interval) { ticks += interval; g_bc_us = ticks; }
static int route_active(void) { return scenario == 1; }
static int f15_aa_session(int *connecting) { *connecting = 0; return scenario == 5; }
static int dsi_host_of(unsigned key) { if (key==0x8200 && scenario>=10) return 0x102;
    return key == 0x8202 && scenario != 4 && scenario != 10 ? 0x101 : 0; }
static int read_small(const char *name, char *buf, int size) {
    if (strcmp(name, SLP_CAR)) return -1;
    return snprintf(buf, size, "gear 3\nnav 0\nspeed %d\nmode 4\n", scenario == 2);
}
static int start_client(int expect) { return expect ? 1 : 0; }
static int hud_is_free(const char *name) { (void)name; return 1; }
static int dsi_up(void) { return 1; }
static void dsi_stop(void) {}
static void note_sent(const struct hud_call *call) { (void)call; }
static u32 env_num(const char *name, int val, int min, int max) {
    (void)name; (void)min; (void)max; return scenario == 9 && strstr(name,"MINIMAL") ? 1 : (u32)val;
}
static int dsi_send_tx(u16 device, u8 fblock, u8 inst, u16 fkt, u8 op, const u8 *p, u32 n, u32 tx) {
    if (device != (inst ? 0x101 : 0x102) || fblock != 0x82 || inst != hud_instance || op != HUD_OP_CALL || tx) exit(90);
    if (fkt != 0xC04) {
        if ((fkt != HUD_SET_VISIBILITY && fkt != HUD_REMOVE_ALL) ||
            (p[1] != 0x10 && p[1] != 0x13)) exit(91);
        if(inst != ((scenario==10 || scenario==12) ? 0 : 2)) exit(99);
        ++writes;
        return 0;
    }
    if (n != 2 && n != 3) exit(92);
    if (scenario != 3 && g_scan_on) {
        struct scan_ans reply = {scenario == 8 ? 0 : inst, HUD_OP_RESULTACK, 6, {0, p[1], 0, p[1] == 0x10 ? 252 : 250, 0, scenario == 7 || (scenario==12 && inst==2) || (scenario==13 && !inst) ? 115 : 116}};
        g_scan[0] = reply;
        g_scan_n = 1;
    }
    return 0;
}
static int hud_bitmap(u16 handle, const struct bmp *bmp, u32 wait, u32 *n) {
    (void)wait; (void)n;
    if (handle != 0x13 || bmp->w != 250 || bmp->h != 116 || g_bmp_hdr[0] != 0x81) exit(93);
    if (hud_instance != ((scenario==10 || scenario==12) ? 0 : 2)) exit(98);
    ++bitmaps;
    return scenario == 6 ? -1 : HUD_OP_RESULTACK;
}

#include "f_series_6wb_trial.inc"

int main(int argc, char **argv) {
    if (argc != 2) return 94;
    scenario = atoi(argv[1]);
    int result = run_6wb_layout_trial();
    if ((scenario == 0 || scenario == 9 || scenario==10 || scenario==12 || scenario==13) && (result || bitmaps != 1 || writes != 6)) return 95;
    if (((scenario >= 1 && scenario <= 5)||scenario==7||scenario==8||scenario==11) && (!result || writes || bitmaps)) return 96;
    if (scenario == 6 && (!result || bitmaps != 1 || writes != 6)) return 97;
    return 0;
}
