/* NEON vs scalar check of display/epd.c's pixel loops (tests/epd-neon-test.sh): epd.c is included as it is (its main renamed), the
   same program is built twice for 32-bit ARM - with -mfpu=neon (the shipped build: 16 pixels at a time) and with vfpv3-d16
   (scalar only) - and both print one hash per case; the hashes must be identical. Cases: panel widths with and without a tail
   after the last 16-pixel block (1272, 1248, 1236, 1072, 17, 16, 15, 33 ...), x offsets, rows of one pixel, gamma / invert /
   light filter settings, and noise / text-like / white / all-dark pictures. Also reads the exact last pixel of every buffer
   (an over-read shows up under qemu as a different hash or a crash). */
#define main epd_main_unused
#include "../../display/epd.c"
#undef main

static unsigned long long fnv(const uint8_t *p, size_t n) { unsigned long long h = 1469598103934665603ULL; for (size_t i = 0; i < n; i++) { h ^= p[i]; h *= 1099511628211ULL; } return h; }
static unsigned rnd_s = 12345;
static unsigned rnd(void) { rnd_s = rnd_s * 1664525u + 1013904223u; return rnd_s >> 8; }

int main(void)
{
    static const int widths[] = { 1272, 1248, 1236, 1072, 1200, 33, 31, 17, 16, 15, 3, 1 };
    static const int kinds = 5;
    unsigned long long total = 0;
    for (int gi = 0; gi < 4; gi++) {
        g_invert = gi & 1; g_lightf = (gi >> 1) ? 2 : 0; g_darken = gi == 3;
        build_lut(gi == 0 ? 1.0 : 1.3);
        for (size_t wi = 0; wi < sizeof(widths) / sizeof(widths[0]); wi++) {
            for (int kind = 0; kind < kinds; kind++) {
                int w = widths[wi], h = 7, stride = (w + 5) * 4, x = (int)(rnd() % 5);
                /* exact-size heap buffers: the byte after the last pixel is not ours (ASan would see an over-read) */
                size_t rows = (size_t)h * stride;
                uint8_t *src = malloc(rows), *dst = malloc((size_t)w * h), *dst2 = malloc((size_t)w * h), *img = malloc((size_t)w * h);
                for (size_t i = 0; i < rows; i++) {
                    unsigned v = rnd() & 255;
                    src[i] = kind == 0 ? v : kind == 1 ? ((rnd() & 7) ? 255 : 0) : kind == 2 ? 255 : kind == 3 ? (v & 0x3f) : (uint8_t)(((i / 4) & 3) * 80);
                }
                rgba_to_y8_opaque(src, stride, x, 0, w, h, dst);
                rgba_to_y8_fast(src, stride, x, 0, w, h, dst2);
                memcpy(img, dst, (size_t)w * h);
                lightf_pass(img, w, w, h, 0, h);
                unsigned long long a = fnv(dst, (size_t)w * h), b = fnv(dst2, (size_t)w * h), c = fnv(img, (size_t)w * h);
                /* diff_row_y8 / diff_row_rgba / rgb565_to_y8_diff_row parity */
                unsigned long long dhash = 1469598103934665603ULL;
                uint16_t *src565 = malloc((size_t)w * sizeof(uint16_t));
                uint8_t *y565 = malloc((size_t)w);
                uint32_t *ra = malloc((size_t)w * 4), *rb = malloc((size_t)w * 4);
                for (int r = 0; r < h; r++) {
                    int xa = -1, xb = -1;
                    int ch = diff_row_y8(dst + (size_t)r * w, img + (size_t)r * w, w, &xa, &xb);
                    dhash = (dhash ^ (unsigned long long)(ch * 131 + xa * 17 + xb)) * 1099511628211ULL;
                }
                for (int i = 0; i < w; i++) {
                    uint32_t v = (rnd() & 0xff) | ((rnd() & 0xff) << 8) | ((rnd() & 0xff) << 16) | 0xff000000u;
                    ra[i] = v; rb[i] = v;
                    src565[i] = (uint16_t)(rnd() & 0xffff);
                }
                if (kind != 2 && w > 0) rb[rnd() % (unsigned)w] ^= 0x00010203u;
                int rxa = -1, rxb = -1;
                int rch = diff_row_rgba(ra, rb, w, &rxa, &rxb);
                dhash = (dhash ^ (unsigned long long)(rch * 257 + rxa * 31 + rxb)) * 1099511628211ULL;
                int sxa = -1, sxb = -1;
                int sch = rgb565_to_y8_diff_row(src565, y565, dst, w, &sxa, &sxb);
                dhash = (dhash ^ fnv(y565, (size_t)w) ^ (unsigned long long)(sch * 19 + sxa * 7 + sxb)) * 1099511628211ULL;
                printf("g%d w%d k%d x%d opaque=%016llx fast=%016llx lightf=%016llx diff=%016llx\n", gi, w, kind, x, a, b, c, dhash);
                total ^= a * 31 + b * 17 + c + dhash * 13;
                free(src565); free(y565); free(ra); free(rb);
                free(src); free(dst); free(dst2); free(img);
            }
        }
    }
    printf("TOTAL %016llx\n", total);
    return 0;
}
