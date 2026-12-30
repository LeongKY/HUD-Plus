/* SPDX-License-Identifier: MIT */
#include "dsi.h"
#include "hud.h"
#include "qnx.h"

static unsigned replies;

static void line(const char *text)
{
    const char *end = text;
    while (*end) ++end;
    write(1, text, (unsigned long)(end - text));
}

static void on_reply(const struct dsi_msg *msg)
{
    char text[128];
    unsigned offset, handle, width, height;
    if (msg->kind != 2 || msg->fb != 0x82 || msg->fkt != 0xC04 ||
        msg->tgt != dsi_self() || (msg->inst != 0 && msg->inst != 2) ||
        msg->src != dsi_host_of(0x8200 | msg->inst))
        return;
    if (msg->op != HUD_OP_RESULTACK || (msg->len != 6 && msg->len != 7))
        return;
    offset = msg->len - 4;
    handle = (msg->p[0] << 8) | msg->p[1];
    width = (msg->p[offset] << 8) | msg->p[offset + 1];
    height = (msg->p[offset + 2] << 8) | msg->p[offset + 3];
    snprintf(text, sizeof text, "SIZE 82/%02x device %04x handle %02x: %u x %u (reply %u bytes)\n",
             (unsigned)msg->inst, (unsigned)msg->src, handle, width, height, msg->len);
    line(text);
    ++replies;
}

__attribute__((constructor)) static void run_probe(void)
{
    static const u8 handles[] = { 0x10, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1D, 0x1F, 0x20, 0x21 };
    char text[128];
    unsigned i, instance, length;
    line("HUD Plus 6WB Auto terminal probe\n");
    dsi_set_hook(on_reply);
    if (dsi_start("hudplus-6wb", 3000) != DSI_UP) {
        snprintf(text, sizeof text, "DSI start failed: %s\n", dsi_why());
        line(text);
        dsi_stop();
        _exit(3);
    }
    for (i = 0; i < 30 && (!dsi_host_of(0x8200) || !dsi_host_of(0x8202)); ++i)
        usleep(100000);
    for (instance = 0; instance <= 2; instance += 2) {
        const u16 host = dsi_host_of(0x8200 | instance);
        unsigned failed = 0;
        snprintf(text, sizeof text, "REGISTRY 82/%02x device %04x\n", instance, (unsigned)host);
        line(text);
        if (!host) continue;
        for (length = 2; length <= 3; ++length) {
            for (i = 0; i < sizeof handles; ++i) {
                const u8 payload[] = { 0, handles[i], 1 };
                failed += dsi_send_tx(host, 0x82, (u8)instance, 0xC04, HUD_OP_CALL, payload, length, 0) != 0;
                usleep(80000);
            }
        }
        snprintf(text, sizeof text, "REQUESTS 82/%02x rejected on send: %u\n", instance, failed);
        line(text);
    }
    usleep(1500000);
    dsi_stop();
    snprintf(text, sizeof text, "Probe complete. %u size replies.\n", replies);
    line(text);
    _exit(replies ? 0 : 4);
}
