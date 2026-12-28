// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#ifndef HUDPLUS_G30_CDS_SNAPSHOT_H
#define HUDPLUS_G30_CDS_SNAPSHOT_H

// Fixed-size publication in QNX /dev/shmem, which may not support rename.
struct G30CdsSnapshot {
    unsigned begin;
    int publisher;
    int rpm;
    int gear;
    int mode; // Normalized G30 snapshot code, see g30_hud_modes.hpp.
    int guidance;
    int dayNight;
    unsigned end;
};

#endif
