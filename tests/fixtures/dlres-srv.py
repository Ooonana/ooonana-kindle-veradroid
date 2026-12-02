#!/usr/bin/env python3
"""Test server for tests/dl-resilience-test.sh (threaded; 127.0.0.1; port written to PORTFILE).
   /main/<path>         the file ROOT/<path> (Range -> 206)
   /m-ok/main/<path>    mirror, same file
   /m-stall/main/<p>    mirror that answers the 256 KB probe, then for bigger ranges sends 1 MB and hangs (20 s) -> low-speed timeout
   /m-cut/main/<p>      mirror that answers the probe, then for bigger ranges sends 100 KB and closes the connection (curl 18)
   /m-none/main/<p>     mirror that answers 404 for everything
   /m-bad/main/<p>      mirror with other content of the same size
   /<x>/api/mirrors     JSON list from ROOT/../mirrors.json (x = main | nolist: 404 | slowlist: waits 8 s | empty-list: {"ok":true})
Every request is logged to ROOT/../requests.log."""
import http.server, os, re, sys, time, socketserver
ROOT, PORTFILE = sys.argv[1], sys.argv[2]
LOG = os.path.join(os.path.dirname(os.path.abspath(ROOT)), 'requests.log')


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        p = self.path.split('?')[0]
        with open(LOG, 'a') as f:
            f.write('%s %s\n' % (p, self.headers.get('Range', '-')))
        parts = p.lstrip('/').split('/', 1)
        mode, rest = parts[0], (parts[1] if len(parts) > 1 else '')
        if rest == 'api/mirrors':
            if mode == 'nolist':
                return self.send_error(404)
            if mode == 'slowlist':
                time.sleep(8)
            body = b'{"ok":true}' if mode == 'empty-list' else open(os.path.join(os.path.dirname(os.path.abspath(ROOT)), 'mirrors.json'), 'rb').read()
            self.send_response(200); self.send_header('Content-Length', str(len(body))); self.end_headers()
            try:
                self.wfile.write(body)
            except Exception:
                pass
            return
        if mode == 'm-none':
            return self.send_error(404)
        if mode.startswith('m-'):
            if not rest.startswith('main/'):
                return self.send_error(404)
            rest = rest[len('main/'):]
        elif mode != 'main':
            return self.send_error(404)
        f = os.path.join(ROOT, rest)
        if not rest or '..' in rest or not os.path.isfile(f):
            return self.send_error(404)
        data = open(f, 'rb').read()
        if mode == 'm-bad':
            data = bytes(b ^ 0x55 for b in data)
        start, end = 0, len(data) - 1
        m = re.match(r'bytes=(\d+)-(\d*)', self.headers.get('Range', ''))
        if m and int(m.group(1)) < len(data):
            start = int(m.group(1))
            end = min(int(m.group(2)), len(data) - 1) if m.group(2) else len(data) - 1
            self.send_response(206)
            self.send_header('Content-Range', 'bytes %d-%d/%d' % (start, end, len(data)))
        else:
            self.send_response(200)
        n = end + 1 - start
        self.send_header('Content-Length', str(n))
        self.send_header('Accept-Ranges', 'bytes')
        self.end_headers()
        try:
            if mode in ('m-stall', 'm-cut') and n > 262144:
                part = 1048576 if mode == 'm-stall' else 102400
                self.wfile.write(data[start:start + part]); self.wfile.flush()
                if mode == 'm-stall':
                    time.sleep(20)
                self.close_connection = True
                return
            self.wfile.write(data[start:end + 1])
        except Exception:
            pass


class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True


srv = S(('127.0.0.1', 0), H)
open(PORTFILE, 'w').write(str(srv.server_address[1]))
srv.serve_forever()
