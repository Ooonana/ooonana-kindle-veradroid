package com.veradroid.home;

import android.graphics.Bitmap;
import android.graphics.Color;

/**
 * 极简纯 Java 离线 QR Code 生成器（Byte 模式，容错等级 L，自动选择 Version 1–4，支持最多 78 字节 UTF-8）。
 * 专用于局域网网页传书地址（如 http://<局域网地址>:8080），零外部依赖、零网络请求。
 */
final class QrGen {
    private static final int[] VER_CAP = { 0, 17, 32, 53, 78 };
    private static final int[] VER_TOTAL_CW = { 0, 26, 44, 70, 100 };
    private static final int[] VER_EC_CW = { 0, 7, 10, 15, 20 };
    private static final int[] VER_ALIGN = { 0, 0, 18, 22, 26 };

    private static final int[] EXP = new int[512];
    private static final int[] LOG = new int[256];
    static {
        int x = 1;
        for (int i = 0; i < 255; i++) {
            EXP[i] = x;
            LOG[x] = i;
            x <<= 1;
            if ((x & 0x100) != 0) x ^= 0x11d;
        }
        for (int i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
    }

    static Bitmap make(String text, int targetPx) {
        if (text == null || text.length() == 0) return null;
        byte[] data;
        try { data = text.getBytes("UTF-8"); } catch (Exception e) { return null; }
        int ver = 0;
        for (int v = 1; v <= 4; v++) {
            if (data.length <= VER_CAP[v]) { ver = v; break; }
        }
        if (ver == 0) return null;

        int size = 17 + ver * 4;
        int totalCw = VER_TOTAL_CW[ver];
        int ecCw = VER_EC_CW[ver];
        int dataCw = totalCw - ecCw;

        // 1. Encode bit stream: Mode 0100 (Byte) + 8-bit length + bytes + terminator + pad
        int[] cw = new int[totalCw];
        int bitPos = 0;
        bitPos = putBits(cw, bitPos, 0x4, 4);
        bitPos = putBits(cw, bitPos, data.length, 8);
        for (int i = 0; i < data.length; i++) bitPos = putBits(cw, bitPos, data[i] & 0xff, 8);
        int maxBits = dataCw * 8;
        int term = Math.min(4, maxBits - bitPos);
        bitPos = putBits(cw, bitPos, 0, term);
        while ((bitPos & 7) != 0) bitPos++;
        int padIdx = bitPos / 8;
        int[] pads = { 0xec, 0x11 };
        for (int p = 0; padIdx < dataCw; padIdx++, p ^= 1) cw[padIdx] = pads[p];

        // 2. Reed-Solomon EC codewords (single block for V1..V4 EC-L)
        int[] gen = rsGen(ecCw);
        int[] rem = new int[ecCw];
        for (int i = 0; i < dataCw; i++) {
            int factor = cw[i] ^ rem[0];
            System.arraycopy(rem, 1, rem, 0, ecCw - 1);
            rem[ecCw - 1] = 0;
            if (factor != 0) {
                for (int j = 0; j < ecCw; j++) {
                    rem[j] ^= gfMul(gen[j], factor);
                }
            }
        }
        System.arraycopy(rem, 0, cw, dataCw, ecCw);

        // 3. Matrix setup: function patterns
        boolean[][] dark = new boolean[size][size];
        boolean[][] func = new boolean[size][size];
        drawFinder(dark, func, 0, 0, size);
        drawFinder(dark, func, size - 7, 0, size);
        drawFinder(dark, func, 0, size - 7, size);
        if (VER_ALIGN[ver] > 0) drawAlign(dark, func, VER_ALIGN[ver], VER_ALIGN[ver]);
        for (int i = 8; i < size - 8; i++) {
            boolean b = (i & 1) == 0;
            dark[6][i] = b; func[6][i] = true;
            dark[i][6] = b; func[i][6] = true;
        }
        // Reserve format info areas + dark module
        for (int i = 0; i < 9; i++) {
            func[8][i] = true;
            func[i][8] = true;
        }
        for (int i = size - 8; i < size; i++) {
            func[8][i] = true;
            func[i][8] = true;
        }
        dark[size - 8][8] = true;
        func[size - 8][8] = true;

        // 4. Place data + EC bits in zigzag columns
        int bitIdx = 0;
        int totalBits = totalCw * 8;
        boolean up = true;
        for (int col = size - 1; col >= 1; col -= 2) {
            if (col == 6) col--;
            for (int r = 0; r < size; r++) {
                int y = up ? (size - 1 - r) : r;
                for (int c = 0; c < 2; c++) {
                    int x = col - c;
                    if (func[y][x]) continue;
                    boolean bit = false;
                    if (bitIdx < totalBits) {
                        bit = ((cw[bitIdx >> 3] >> (7 - (bitIdx & 7))) & 1) != 0;
                        bitIdx++;
                    }
                    // Apply mask 0: (y + x) % 2 == 0
                    if (((y + x) & 1) == 0) bit = !bit;
                    dark[y][x] = bit;
                }
            }
            up = !up;
        }

        // 5. Format info for EC-L (01) + Mask 0 (000) -> 5-bit data 01000 -> 15-bit BCH + XOR 0x5412 = 0x77c4
        int fmt = 0x77c4;
        for (int i = 0; i < 6; i++) setFmt(dark, i, 8, (fmt >> i) & 1);
        setFmt(dark, 7, 8, (fmt >> 6) & 1);
        setFmt(dark, 8, 8, (fmt >> 7) & 1);
        setFmt(dark, 8, 7, (fmt >> 8) & 1);
        for (int i = 9; i < 15; i++) setFmt(dark, 8, 14 - i, (fmt >> i) & 1);
        for (int i = 0; i < 8; i++) setFmt(dark, 8, size - 1 - i, (fmt >> i) & 1);
        for (int i = 8; i < 15; i++) setFmt(dark, size - 15 + i, 8, (fmt >> i) & 1);

        // 6. Render crisp 1-bit e-ink Bitmap with 2-module quiet zone
        int quiet = 2;
        int mods = size + quiet * 2;
        int scale = Math.max(2, targetPx / mods);
        int outPx = mods * scale;
        int[] pixels = new int[outPx * outPx];
        java.util.Arrays.fill(pixels, Color.WHITE);
        for (int y = 0; y < size; y++) {
            for (int x = 0; x < size; x++) {
                if (!dark[y][x]) continue;
                int py0 = (y + quiet) * scale;
                int px0 = (x + quiet) * scale;
                for (int dy = 0; dy < scale; dy++) {
                    int row = (py0 + dy) * outPx + px0;
                    for (int dx = 0; dx < scale; dx++) pixels[row + dx] = Color.BLACK;
                }
            }
        }
        return Bitmap.createBitmap(pixels, outPx, outPx, Bitmap.Config.ARGB_8888);
    }

    private static void setFmt(boolean[][] dark, int y, int x, int v) { dark[y][x] = (v != 0); }

    private static int putBits(int[] cw, int bitPos, int val, int n) {
        for (int i = n - 1; i >= 0; i--) {
            if (((val >> i) & 1) != 0) cw[bitPos >> 3] |= (1 << (7 - (bitPos & 7)));
            bitPos++;
        }
        return bitPos;
    }

    private static int gfMul(int a, int b) {
        if (a == 0 || b == 0) return 0;
        return EXP[LOG[a] + LOG[b]];
    }

    private static int[] rsGen(int degree) {
        int[] poly = new int[degree];
        poly[degree - 1] = 1;
        int root = 1;
        for (int i = 0; i < degree; i++) {
            for (int j = 0; j < degree; j++) {
                poly[j] = gfMul(poly[j], root);
                if (j + 1 < degree) poly[j] ^= poly[j + 1];
            }
            root = gfMul(root, 2);
        }
        return poly;
    }

    private static void drawFinder(boolean[][] dark, boolean[][] func, int x0, int y0, int size) {
        for (int dy = -1; dy <= 7; dy++) {
            int y = y0 + dy;
            if (y < 0 || y >= size) continue;
            for (int dx = -1; dx <= 7; dx++) {
                int x = x0 + dx;
                if (x < 0 || x >= size) continue;
                boolean on = dx >= 0 && dx <= 6 && dy >= 0 && dy <= 6 &&
                    (dx == 0 || dx == 6 || dy == 0 || dy == 6 || (dx >= 2 && dx <= 4 && dy >= 2 && dy <= 4));
                dark[y][x] = on;
                func[y][x] = true;
            }
        }
    }

    private static void drawAlign(boolean[][] dark, boolean[][] func, int cx, int cy) {
        for (int dy = -2; dy <= 2; dy++) {
            for (int dx = -2; dx <= 2; dx++) {
                boolean on = Math.abs(dx) == 2 || Math.abs(dy) == 2 || (dx == 0 && dy == 0);
                dark[cy + dy][cx + dx] = on;
                func[cy + dy][cx + dx] = true;
            }
        }
    }
}
