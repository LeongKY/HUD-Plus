/* SPDX-License-Identifier: MIT */
#ifndef AUTO6WB_H
#define AUTO6WB_H
/* Pairs of width/height for handles 10, 13, 14 and 17, indexed by instance / 2. */
static const unsigned char auto6wb_handles[] = {0x10, 0x13, 0x14, 0x17};
static int auto6wb_select(unsigned sizes[2][4][2])
{
    int selected = -1;
    unsigned i, j;
    for (i = 0; i < 2; ++i) {
        for (j = 0; j < 4; ++j)
            if (sizes[i][j][0] != (j ? 250u : 252u) || sizes[i][j][1] != 116u)
                break;
        if (j == 4) {
            if (selected >= 0) return -2;
            selected = (int)i * 2;
        }
    }
    return selected;
}
#endif
