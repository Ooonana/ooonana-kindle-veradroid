package com.veradroid.home;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.File;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Random;
import java.util.Set;

/**
 * Dl slow-source switching (2026-11-21 field report "einkbro 11%, 8 KB/s, 镜像"): a mirror that answers the 256 KB probe
 * quickly and then crawls must be left for the main site, keeping the bytes already downloaded; a single source is never
 * given up. Two local HTTP servers with Range support; the "mirror" serves the probe at full speed and everything else at
 * about 8 KB/s; the main site answers the probe 400 ms later, so the probe picks the mirror (as in the field). Run by tests/store-dl-slow-test.sh.
 */
public class DlSlowTest {
    static byte[] data;
    static int fails;

    static HttpServer server(final long bps, final int[] hits) throws Exception { return server(bps, hits, 0); }

    /** probeMs: extra wait before answering the 256 KB probe (the main site's longer first byte through Cloudflare). */
    static HttpServer server(final long bps, final int[] hits, final long probeMs) throws Exception {
        HttpServer s = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        s.createContext("/", (HttpExchange x) -> {
            hits[0]++;
            String r = x.getRequestHeaders().getFirst("Range");
            long a = 0, b = data.length - 1;
            if (r != null && r.startsWith("bytes=")) {
                String[] p = r.substring(6).split("-", -1);
                a = Long.parseLong(p[0]); if (!p[1].isEmpty()) b = Math.min(b, Long.parseLong(p[1]));
                x.getResponseHeaders().set("Content-Range", "bytes " + a + "-" + b + "/" + data.length);
                x.sendResponseHeaders(206, b - a + 1);
            } else x.sendResponseHeaders(200, data.length);
            boolean probe = a == 0 && b == 262143;
            if (probe && probeMs > 0) try { Thread.sleep(probeMs); } catch (InterruptedException e) { }
            OutputStream o = x.getResponseBody();
            try {
                for (long i = a; i <= b; ) {
                    int n = (int) Math.min(4096, b - i + 1);
                    o.write(data, (int) i, n); i += n;
                    if (bps > 0 && !probe) Thread.sleep(n * 1000L / bps);
                }
            } catch (Exception e) { /* client went away */ }
            try { o.close(); } catch (Exception e) { }
        });
        s.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
        s.start();
        return s;
    }

    static void check(boolean ok, String what) { System.out.println((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; }

    /** Downloads like StoreActivity.download: on Slow go on with the same slow set, other errors retry a few times. */
    static long run(List<String> cands, File out, Set<String> slow, int[] slowHits) throws Exception {
        long t0 = System.currentTimeMillis();
        for (int tries = 0; tries < 6; tries++) {
            try { Dl.fetchOnce(cands, out, data.length, null, slow); if (out.length() == data.length) break; }
            catch (Dl.Slow e) { slowHits[0]++; tries--; }
            catch (java.io.IOException e) { System.out.println("retry: " + e); }
        }
        return System.currentTimeMillis() - t0;
    }

    public static void main(String[] args) throws Exception {
        Dl.WARM_MS = 2500; Dl.WINDOW_MS = 2000; Dl.SLOW_BPS = 48 << 10;
        File dir = Files.createTempDirectory("vd-dl").toFile();
        for (int size : new int[] { 4417011, 1500000 }) {      // EinkBro's size (segmented) and a small app (one connection)
            data = new byte[size]; new Random(size).nextBytes(data);
            int[] mh = {0}, fh = {0};
            HttpServer mirror = server(8 << 10, mh), main = server(0, fh, 400);
            String mu = "http://127.0.0.1:" + mirror.getAddress().getPort() + "/api/store/download/10";
            String fu = "http://127.0.0.1:" + main.getAddress().getPort() + "/api/store/download/10?device_id=x&token=y";
            List<String> cands = new ArrayList<String>(Arrays.asList(mu, fu));
            File out = new File(dir, "a" + size + ".apk"); Dl.clear(out);
            Set<String> slow = new HashSet<String>(); int[] sh = {0};
            long ms = run(cands, out, slow, sh);
            check(out.length() == size && Arrays.equals(Files.readAllBytes(out.toPath()), data), size + " B: complete and identical after switching");
            check(sh[0] == 1 && slow.contains(mu) && !slow.contains(fu), size + " B: mirror given up once (" + sh[0] + "), main kept");
            check(ms < 20000, size + " B: done in " + ms + " ms (8 KB/s alone would take " + (size / 8192) + " s)");
            // a single slow source is never given up: finishes (slowly) without Slow
            byte[] small = Arrays.copyOf(data, 262144 + 200000); data = small;
            File o2 = new File(dir, "b" + size + ".apk"); Dl.clear(o2);
            HttpServer only = server(64 << 10, new int[] {0});
            List<String> one = Arrays.asList("http://127.0.0.1:" + only.getAddress().getPort() + "/x");
            int[] sh2 = {0}; long ms2 = run(one, o2, new HashSet<String>(), sh2);
            check(o2.length() == data.length && sh2[0] == 0, size + " B: one slow source is kept (" + ms2 + " ms, slow=" + sh2[0] + ")");
            mirror.stop(0); main.stop(0); only.stop(0);
        }
        // Signed query forwarding: same-domain direct mirror (dl.wenjin.jp) preserves HMAC sig (avoids 403 probe waste),
        // third-party mirrors strip query, and raw token= is never forwarded to any mirror.
        String signedOrigin = "https://veradroid.wenjin.jp/api/fonts/download/18?uid=1&did=dev1&exp=9999999999&sig=abcdef0123";
        List<String> ms = Arrays.asList("https://dl.wenjin.jp", "https://mirror.example.com", "https://cdn.wenjin.jp/f/{name}");
        List<String> c1 = Dl.candidates(signedOrigin, "", ms);
        check(c1.get(0).equals("https://dl.wenjin.jp/api/fonts/download/18?uid=1&did=dev1&exp=9999999999&sig=abcdef0123"), "same-domain mirror keeps signed query: " + c1.get(0));
        check(c1.get(1).equals("https://mirror.example.com/api/fonts/download/18"), "third-party mirror strips signed query: " + c1.get(1));
        check(c1.get(2).equals("https://cdn.wenjin.jp/f/18"), "template mirror keeps bare {name}: " + c1.get(2));
        check(c1.get(3).equals(signedOrigin), "main site unchanged: " + c1.get(3));
        List<String> c2 = Dl.candidates("https://veradroid.wenjin.jp/api/store/download/5", "device_id=d&token=SECRET", Arrays.asList("https://dl.wenjin.jp"));
        check(c2.get(0).equals("https://dl.wenjin.jp/api/store/download/5"), "raw token query never forwarded to mirror: " + c2.get(0));
        check(c2.get(1).equals("https://veradroid.wenjin.jp/api/store/download/5?device_id=d&token=SECRET"), "raw token kept on main site: " + c2.get(1));
        // Segmented range() must surface HTTP 403/429 as Dl.HttpError with JSON code + error (not plain IOException).
        HttpServer expSrv = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        final byte[] expData = new byte[3 << 20];
        expSrv.createContext("/", (HttpExchange x) -> {
            String r = x.getRequestHeaders().getFirst("Range");
            if (r != null && r.equals("bytes=0-262143")) {
                x.getResponseHeaders().set("Content-Range", "bytes 0-262143/" + expData.length);
                x.sendResponseHeaders(206, 262144);
                try (OutputStream o = x.getResponseBody()) { o.write(expData, 0, 262144); }
            } else {
                byte[] body = "{\"ok\":false,\"code\":\"sig_expired\",\"error\":\"下载链接已过期\"}".getBytes("UTF-8");
                x.getResponseHeaders().set("Content-Type", "application/json");
                x.sendResponseHeaders(403, body.length);
                try (OutputStream o = x.getResponseBody()) { o.write(body); }
            }
        });
        expSrv.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
        expSrv.start();
        File expOut = new File(dir, "exp.apk"); Dl.clear(expOut);
        boolean gotHttpErr = false;
        try {
            Dl.fetchOnce(Arrays.asList("http://127.0.0.1:" + expSrv.getAddress().getPort() + "/api/store/download/9"), expOut, expData.length, null, null);
        } catch (Dl.HttpError he) {
            gotHttpErr = he.code == 403 && "sig_expired".equals(he.errCode) && "下载链接已过期".equals(he.getMessage());
            check(gotHttpErr, "segmented 403 surfaces HttpError(403, sig_expired): code=" + he.code + " errCode=" + he.errCode + " msg=" + he.getMessage());
        } catch (Throwable other) {
            check(false, "segmented 403 should throw HttpError, got " + other);
        }
        if (!gotHttpErr) check(false, "segmented 403 did not throw expected HttpError");
        expSrv.stop(0);
        // A network blip (no probe answers) must not wipe the pieces of a half-done segmented download (hunt 11-26).
        File bo = new File(dir, "blip.apk"); Dl.clear(bo);
        File bs = new File(bo.getPath() + ".seg"); bs.mkdirs();
        Files.write(new File(bs, "plan").toPath(), "3000000 3".getBytes("UTF-8"));
        Files.write(new File(bs, "0").toPath(), new byte[500000]);
        java.net.ServerSocket dead = new java.net.ServerSocket(0); int deadPort = dead.getLocalPort(); dead.close();
        try { Dl.fetchOnce(Arrays.asList("http://127.0.0.1:" + deadPort + "/x"), bo, 3000000, null, null); } catch (Throwable ignored) { }
        check(new File(bs, "0").length() == 500000 && new File(bs, "plan").isFile(), "pieces survive a probe blip");
        // Segmented HTTP 200 fallback: even if another segment hits IOException first and another mirror is reachable
        // (meter != null), sibling segments abort promptly and single() finishes with a fresh Meter.
        final byte[] fbData = new byte[3 << 20];
        new Random(200).nextBytes(fbData);
        final java.util.concurrent.atomic.AtomicInteger segReqs = new java.util.concurrent.atomic.AtomicInteger();
        HttpServer fbSrv = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        fbSrv.createContext("/", (HttpExchange x) -> {
            String r = x.getRequestHeaders().getFirst("Range");
            if (r != null && r.equals("bytes=0-262143")) {
                x.getResponseHeaders().set("Content-Range", "bytes 0-262143/" + fbData.length);
                x.sendResponseHeaders(206, 262144);
                try (OutputStream o = x.getResponseBody()) { o.write(fbData, 0, 262144); }
                return;
            }
            if (r != null && r.startsWith("bytes=")) {
                int k = segReqs.incrementAndGet();
                if (k == 1) {
                    // First segment fails with IOException (abrupt close) before sibling gets HTTP 200
                    x.close();
                    return;
                }
                if (k == 2) {
                    // Second segment gets HTTP 200 (proxy ignored Range)
                    try { Thread.sleep(150); } catch (InterruptedException ignored) { }
                    x.sendResponseHeaders(200, 0);
                    x.close();
                    return;
                }
                // Remaining sibling segments stall until aborted
                try { Thread.sleep(15000); } catch (InterruptedException ignored) { }
                x.close();
                return;
            }
            // Fallback single() request without Range: serve full body
            x.sendResponseHeaders(200, fbData.length);
            try (OutputStream o = x.getResponseBody()) { o.write(fbData); }
        });
        fbSrv.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
        fbSrv.start();
        // Second reachable candidate (slower probe) so fetchOnce creates a non-null Meter
        HttpServer fbBackup = server(0, new int[] {0}, 400);
        String fbU1 = "http://127.0.0.1:" + fbSrv.getAddress().getPort() + "/api/store/download/20";
        String fbU2 = "http://127.0.0.1:" + fbBackup.getAddress().getPort() + "/api/store/download/20";
        File fbOut = new File(dir, "fb200.apk"); Dl.clear(fbOut);
        long fbT0 = System.currentTimeMillis();
        Dl.fetchOnce(Arrays.asList(fbU1, fbU2), fbOut, fbData.length, null, new HashSet<String>());
        long fbMs = System.currentTimeMillis() - fbT0;
        check(fbOut.length() == fbData.length && Arrays.equals(Files.readAllBytes(fbOut.toPath()), fbData), "200 fallback: complete and identical despite sibling IOException");
        check(fbMs < 8000, "200 fallback: sibling segments aborted promptly (" + fbMs + " ms)");
        fbSrv.stop(0); fbBackup.stop(0);
        // Adaptive segment count: <1MB -> 1, 1-16MB -> 4, 16-64MB -> 6, >=64MB -> 8
        check(Dl.segCount(512L << 10) == 1, "segCount(512KB) == 1");
        check(Dl.segCount(1L << 20) == 4, "segCount(1MB) == 4");
        check(Dl.segCount(15L << 20) == 4, "segCount(15MB) == 4");
        check(Dl.segCount(16L << 20) == 6, "segCount(16MB) == 6");
        check(Dl.segCount(63L << 20) == 6, "segCount(63MB) == 6");
        check(Dl.segCount(64L << 20) == 8, "segCount(64MB) == 8");
        check(Dl.segCount(128L << 20) == 8, "segCount(128MB) == 8");
        // Single-segment mid-stream TCP drop recovery: 1 segment drops once mid-transfer and self-heals inline without failing fetchOnce.
        final byte[] dropData = new byte[2 << 20];
        new Random(303).nextBytes(dropData);
        final java.util.concurrent.atomic.AtomicBoolean droppedOnce = new java.util.concurrent.atomic.AtomicBoolean(false);
        final java.util.concurrent.atomic.AtomicInteger dropReqs = new java.util.concurrent.atomic.AtomicInteger(0);
        HttpServer dropSrv = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        dropSrv.createContext("/", (HttpExchange x) -> {
            String r = x.getRequestHeaders().getFirst("Range");
            long a = 0, b = dropData.length - 1;
            if (r != null && r.startsWith("bytes=")) {
                String[] p = r.substring(6).split("-", -1);
                a = Long.parseLong(p[0]); if (!p[1].isEmpty()) b = Math.min(b, Long.parseLong(p[1]));
                x.getResponseHeaders().set("Content-Range", "bytes " + a + "-" + b + "/" + dropData.length);
                x.sendResponseHeaders(206, b - a + 1);
            } else {
                x.sendResponseHeaders(200, dropData.length);
            }
            boolean probe = a == 0 && b == 262143;
            boolean shouldDrop = !probe && a > 0 && droppedOnce.compareAndSet(false, true);
            if (!probe) dropReqs.incrementAndGet();
            OutputStream o = x.getResponseBody();
            try {
                long limit = shouldDrop ? a + ((b - a + 1) / 3) : b + 1;
                for (long i = a; i < limit; ) {
                    int n = (int) Math.min(8192, limit - i);
                    o.write(dropData, (int) i, n); i += n;
                }
                o.flush();
                if (shouldDrop) {
                    x.close();
                    return;
                }
            } catch (Exception ignored) { }
            try { o.close(); } catch (Exception ignored) { }
        });
        dropSrv.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
        dropSrv.start();
        File dropOut = new File(dir, "drop-recover.apk"); Dl.clear(dropOut);
        Dl.fetchOnce(Arrays.asList("http://127.0.0.1:" + dropSrv.getAddress().getPort() + "/api/store/download/30"), dropOut, dropData.length, null, null);
        check(droppedOnce.get() && dropReqs.get() >= 5, "single-segment mid-stream drop triggered inline retry (reqs=" + dropReqs.get() + ")");
        check(dropOut.length() == dropData.length && Arrays.equals(Files.readAllBytes(dropOut.toPath()), dropData), "single-segment mid-stream drop: complete and identical in one fetchOnce");
        dropSrv.stop(0);
        System.out.println(fails == 0 ? "DlSlowTest: ok" : "DlSlowTest: " + fails + " failed");
        System.exit(fails == 0 ? 0 : 1);
    }
}
