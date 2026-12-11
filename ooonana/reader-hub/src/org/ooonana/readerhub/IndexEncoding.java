// SPDX-License-Identifier: Apache-2.0
package org.ooonana.readerhub;
import java.io.IOException;
import java.util.Arrays;

/** Base64 (RFC 4648) for the existing canonical private index, without API-26 APIs. */
final class IndexEncoding {
    private static final char[] ALPHABET =
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".toCharArray();
    private static final int[] VALUES = new int[128];
    static {
        Arrays.fill(VALUES, -1);
        for (int i = 0; i < ALPHABET.length; ++i) VALUES[ALPHABET[i]] = i;
    }
    private IndexEncoding() {}

    static String encode(byte[] input) {
        char[] output = new char[4 * ((input.length + 2) / 3)];
        for (int i = 0, j = 0; i < input.length; ) {
            int a = input[i++] & 255;
            boolean hasB = i < input.length;
            int b = hasB ? input[i++] & 255 : 0;
            boolean hasC = i < input.length;
            int c = hasC ? input[i++] & 255 : 0;
            output[j++] = ALPHABET[a >> 2];
            output[j++] = ALPHABET[((a & 3) << 4) | (b >> 4)];
            output[j++] = hasB ? ALPHABET[((b & 15) << 2) | (c >> 6)] : '=';
            output[j++] = hasC ? ALPHABET[c & 63] : '=';
        }
        return new String(output);
    }

    private static int value(char c) throws IOException {
        if (c >= VALUES.length || VALUES[c] < 0) throw new IOException("Invalid Base64 digit");
        return VALUES[c];
    }

    static byte[] decode(String input) throws IOException {
        int n = input.length();
        if (n == 0) return new byte[0];
        if (n > Library.MAX_STATE || n % 4 != 0) throw new IOException("Invalid Base64 length");
        int padding = input.charAt(n - 1) != '=' ? 0 : input.charAt(n - 2) != '=' ? 1 : 2;
        byte[] output = new byte[n / 4 * 3 - padding];
        for (int i = 0, j = 0; i < n; i += 4) {
            int a = value(input.charAt(i));
            int b = value(input.charAt(i + 1));
            output[j++] = (byte) ((a << 2) | (b >> 4));
            if (i == n - 4 && padding == 2) {
                if ((b & 15) != 0) throw new IOException("Noncanonical Base64");
                break;
            }
            int c = value(input.charAt(i + 2));
            output[j++] = (byte) ((b << 4) | (c >> 2));
            if (i == n - 4 && padding == 1) {
                if ((c & 3) != 0) throw new IOException("Noncanonical Base64");
                break;
            }
            int d = value(input.charAt(i + 3));
            output[j++] = (byte) ((c << 6) | d);
        }
        return output;
    }
}
