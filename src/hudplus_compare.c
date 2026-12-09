/* SPDX-License-Identifier: MIT */
/* The F15 head unit has no cmp. Load this helper in a throwaway /bin/cat
   process so the installer can compare its source plugin before swapping it. */
#include "qnx.h"

static int fill(int fd, char *buffer, int capacity)
{
    int used = 0;
    while (used < capacity) {
        long n = read(fd, buffer + used, (unsigned long)(capacity - used));
        if (n < 0)
            return -1;
        if (!n)
            break;
        used += (int)n;
    }
    return used;
}

__attribute__((constructor)) static void compare_files(void)
{
    const char *expected = getenv("HUD_CHECK_UPLOADED");
    const char *installed = getenv("HUD_CHECK_INSTALLED");
    char a[1024], b[1024];
    int left, right;

    if (!expected || !installed)
        _exit(2);
    left = open(expected, QNX_O_RDONLY);
    right = open(installed, QNX_O_RDONLY);
    if (left < 0 || right < 0)
        _exit(2);
    for (;;) {
        int i, na = fill(left, a, sizeof a), nb = fill(right, b, sizeof b);
        if (na < 0 || nb < 0)
            _exit(2);
        if (na != nb)
            _exit(1);
        if (!na) {
            static const char match[] = "HUD Plus comparison matched\n";
            if (write(1, match, sizeof match - 1) != (long)(sizeof match - 1))
                _exit(2);
            _exit(0);
        }
        for (i = 0; i < na; i++)
            if (a[i] != b[i])
                _exit(1);
    }
}
