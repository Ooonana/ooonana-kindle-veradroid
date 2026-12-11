/* Host-side validation utility for raw interleaved signed 16-bit little-endian PCM.
 * No Bluetooth/device management, amplification, or mixer-wide controls. */
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv)
{
    char *end;
    long percent;
    unsigned char buf[8192];
    size_t carry = 0;
    if (argc != 2 || argv[1][0] < '0' || argv[1][0] > '9') goto usage;
    errno = 0;
    percent = strtol(argv[1], &end, 10);
    if (errno || *end || percent < 0 || percent > 100) goto usage;
    for (;;) {
        size_t n = fread(buf + carry, 1, sizeof(buf) - carry, stdin) + carry;
        size_t ready = n & ~(size_t)1;
        if (ferror(stdin)) {
            perror("read PCM");
            return 1;
        }
        for (size_t i = 0; i < ready; i += 2) {
            unsigned sample = buf[i] | ((unsigned)buf[i + 1] << 8);
            int32_t signed_sample = sample >= 32768u ? (int32_t)sample - 65536 : (int32_t)sample;
            uint16_t out = (uint16_t)(signed_sample * percent / 100);
            buf[i] = (unsigned char)out;
            buf[i + 1] = (unsigned char)(out >> 8);
        }
        if (ready && fwrite(buf, 1, ready, stdout) != ready) {
            perror("write PCM");
            return 1;
        }
        carry = n - ready;
        if (carry) buf[0] = buf[ready];
        if (feof(stdin)) break;
    }
    if (fflush(stdout) == EOF) {
        perror("flush PCM");
        return 1;
    }
    if (carry) {
        fputs("truncated 16-bit PCM sample\n", stderr);
        return 1;
    }
    return 0;
usage:
    fprintf(stderr, "usage: %s VOLUME_PERCENT (0-100; raw PCM on stdin/stdout)\n", argv[0]);
    return 2;
}
