#!/usr/bin/env python3
"""Fuzz / stress driver for veradroid-input (tests/vinput-fuzz-test.sh), on top of the fake evdev / uinput shim of
tests/vinput/fakeevdev.c. Random frames for every source protocol (B / A / A with tracking ids / single touch): valid
finger streams with random gestures AND hostile raw events (slot numbers out of range, negative coordinates, absurd
tracking ids, unknown types and codes, SYN_DROPPED, frames of hundreds of events, truncated event structs), plus random
--inject lines and signals (USR1 / USR2). (No truncated event structs: evdev never returns them and vinput treats a short read as the device being gone.) Pass: the process is still alive until the input ends, exits 0, the sanitizer
output is empty, and with a finger left down and no more events it sleeps (CPU use < 5 % over 2 s: the poll()
spin class of bug). usage: fuzz.py VINPUT_SANITIZED_BINARY SHIM.so [seconds] [seed]"""
import os, random, signal, struct, subprocess, sys, tempfile, time

EVFMT = 'llHHi'
EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
SLOT, MAJOR, PX, PY, TID = 0x2f, 0x30, 0x35, 0x36, 0x39
INJ = ['tap 500 800', 'tap -5 99999', 'down 500 800', 'move 520 800', 'move -1 -1', 'up', 'swipe 900 800 200 820 200', 'swipe 0 0 0 0 0', 'reset freeze', 'reset',
       'tap', 'down', 'move', 'swipe 1 2', 'garbage ' * 40, 'tap 99999999999 5', 'swipe 600 1690 600 1000 50', 'swipe 600 5 600 700 50', 'down 5 5', 'down 1270 1690']


def ev(r, t, c, v, now):
    return struct.pack(EVFMT, int(now), int((now % 1) * 1e6), t, c, v)


def run_one(binary, shim, proto, seconds, seed, extra):
    r = random.Random(seed)
    d = tempfile.mkdtemp(prefix='vtfz-')
    fifo, log, gconf, ifile = [os.path.join(d, n) for n in ('touch', 'log', 'gestures', 'inject')]
    os.mkfifo(fifo)
    open(gconf, 'w').write('G_EDGE_BACK=1\nG_EDGE_PANEL=1\nG_EDGE_THIRDS=%d\nSCROLL_PX=%d\nPASS_PX=%d\nTAP_PX=%d\n' % (r.randint(0, 1), r.choice([0, 20]), r.choice([0, 12]), r.choice([0, 28])))
    env = dict(os.environ, LD_PRELOAD=os.popen('gcc -print-file-name=libasan.so').read().strip() + ':' + shim, VT_SRC=fifo, VT_CAPS=proto, VT_OUT=d,
               VT_SLOTS=str(r.choice([2, 10, 32])), ASAN_OPTIONS='detect_leaks=0', UBSAN_OPTIONS='print_stacktrace=1')
    if r.random() < .3: env['VT_NOBTN'] = '1'
    if r.random() < .3: env['VT_PRES'] = '255'
    p = subprocess.Popen([binary, fifo, log, '', '--gconf', gconf, '--w', '1272', '--h', '1696', '--edge', '120', '--window', '40', '--inject', ifile,
                          '--corner-ms', '300', '--stuck-ms', '200'] + extra, env=env, stderr=subprocess.PIPE, stdout=subprocess.PIPE)
    w = open(fifo, 'wb', buffering=0)
    time.sleep(0.5)
    t_end = time.time() + seconds
    held = set()
    while time.time() < t_end and p.poll() is None:
        now = time.time()
        k = r.random()
        out = b''
        if k < .55:                                   # a plausible frame for this protocol
            nfing = r.choice([1, 1, 1, 2, 2, 3])
            slots = r.sample(range(0, 10), nfing)
            for s in slots:
                x, y = r.choice([r.randint(0, 1271), r.choice([0, 1, 1271, 1272]), 640]), r.choice([r.randint(0, 1695), r.choice([0, 2, 1694, 1695, 1696]), 1690])
                if proto == 'B':
                    out += ev(r, EV_ABS, SLOT, s, now)
                    if s not in held: out += ev(r, EV_ABS, TID, r.randint(0, 65535), now); held.add(s)
                    out += ev(r, EV_ABS, PX, x, now) + ev(r, EV_ABS, PY, y, now)
                elif proto == 'ST':
                    out += ev(r, EV_ABS, 0, x, now) + ev(r, EV_ABS, 1, y, now) + ev(r, EV_KEY, 0x14a, 1, now)
                    break
                else:
                    if proto == 'AID': out += ev(r, EV_ABS, TID, 100 + s, now)
                    out += ev(r, EV_ABS, PX, x, now) + ev(r, EV_ABS, PY, y, now) + ev(r, EV_SYN, 2, 0, now)
            out += ev(r, EV_SYN, 0, 0, now)
        elif k < .70:                                 # lifts
            if proto == 'B':
                for s in list(held):
                    if r.random() < .6: out += ev(r, EV_ABS, SLOT, s, now) + ev(r, EV_ABS, TID, -1, now); held.discard(s)
            elif proto == 'ST':
                out += ev(r, EV_KEY, 0x14a, 0, now)
            else:
                out += ev(r, EV_SYN, 2, 0, now)
            out += ev(r, EV_SYN, 0, 0, now)
        elif k < .85:                                 # hostile raw events
            for _ in range(r.randint(1, 600 if r.random() < .1 else 12)):
                t = r.choice([EV_ABS, EV_ABS, EV_ABS, EV_KEY, EV_SYN, 2, 5, 0x15, 0xffff])
                c = r.choice([SLOT, TID, PX, PY, MAJOR, 0x3a, 0, 1, 0x3b, 0x3f, 0x40, 0xffff, r.randint(0, 0x70), 0x14a, 2, 3])
                v = r.choice([0, 1, -1, 31, 32, 63, 64, 65, 255, 1271, 1272, 1696, 99999, 2147483647, -2147483648, r.randint(-5, 80)])
                out += ev(r, t, c, v, now)
            out += ev(r, EV_SYN, r.choice([0, 0, 0, 3]), 0, now)
        elif k < .93:
            with open(ifile, 'w') as f: f.write(r.choice(INJ) + '\n')
        elif k < .96:
            p.send_signal(r.choice([signal.SIGUSR1, signal.SIGUSR2]))
        if out:
            try: w.write(out)
            except (BrokenPipeError, OSError): break
        time.sleep(r.choice([0, 0.001, 0.005, 0.02, 0.05, 0.12]))
    alive = p.poll() is None
    cpu = None
    if alive:
        # leave a finger down (sometimes) and go quiet: the process must sleep, not spin
        try:
            p.send_signal(signal.SIGUSR2)
            now = time.time()
            if proto == 'B': w.write(ev(r, EV_ABS, SLOT, 0, now) + ev(r, EV_ABS, TID, 4242, now) + ev(r, EV_ABS, PX, 640, now) + ev(r, EV_ABS, PY, 5, now) + ev(r, EV_SYN, 0, 0, now))
            time.sleep(4)
            def jiffies():
                s = open('/proc/%d/stat' % p.pid).read().rsplit(')', 1)[1].split()
                return int(s[11]) + int(s[12])
            j0 = jiffies(); time.sleep(2); j1 = jiffies()
            cpu = (j1 - j0) / os.sysconf('SC_CLK_TCK') / 2.0
        except (OSError, IndexError):
            alive = p.poll() is None
    try: w.close()
    except OSError: pass
    try: rc = p.wait(timeout=8)
    except subprocess.TimeoutExpired: p.kill(); rc = 'hang'
    err = (p.stderr.read() + p.stdout.read()).decode('latin1')
    bad = [l for l in err.splitlines() if 'AddressSanitizer' in l or 'runtime error' in l]
    return alive, cpu, rc, bad, err, d


def main():
    binary, shim = sys.argv[1], sys.argv[2]
    secs = float(sys.argv[3]) if len(sys.argv) > 3 else 12
    seed0 = int(sys.argv[4]) if len(sys.argv) > 4 else int(time.time()) % 100000
    cases = [('B', []), ('B', ['--rotate', '90']), ('B', ['--rotate', '270', '--vw', '1200']), ('A', []), ('AID', []), ('ST', []), ('ST', ['--rotate', '180'])]
    fails = 0
    for i, (proto, extra) in enumerate(cases):
        alive, cpu, rc, bad, err, d = run_one(binary, shim, proto, secs, seed0 + i, extra)
        ok = alive and rc == 0 and not bad and (cpu is None or cpu < 0.05)
        print('%s %s %s seed=%d alive=%s rc=%s idle_cpu=%s' % ('ok  ' if ok else 'FAIL', proto, ' '.join(extra), seed0 + i, alive, rc, cpu), flush=True)
        for l in bad[:5]: print('     ' + l)
        if not ok:
            fails += 1; print('     kept', d)
            if not bad: print('     ' + err[-600:].replace('\n', '\n     '))
        else: subprocess.call(['rm', '-rf', d])
    sys.exit(1 if fails else 0)


main()
