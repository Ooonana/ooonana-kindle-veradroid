#!/usr/bin/env python3
"""Fuzz / stress driver for veradroid-epd (tests/epd-fuzz-test.sh). Feeds the bridge random FIFO lines (every command with
hostile arguments, garbage bytes, over-long lines without a newline, rectangles outside the screen) and random pictures in
the shared buffer, for several argument sets (plain / rotated / colour). Pass criteria: the bridge is still alive, the
sanitizer logs are empty, and once the input stops it goes idle (CPU use over a 2 s window below 5 % - a 100 % spin is the
bug class this guards against). usage: fuzz.py EPD_BINARY [seconds-per-run] [seed]"""
import os, random, signal, subprocess, sys, tempfile, time

W, H = 1272, 1696
PAGE = W * H * 4
CMDS = ['REDRAW', 'FULL', 'VERIFY', 'QPASS', 'COLOR', 'ROT', 'SET', 'TOUCH', 'H', 'FAST', 'FREEZE', 'FLIPINPUT', 'FLIPCOUNT', 'DIR',
        'ANIMHOLD', 'SWIPEOK', 'ANIM', 'PWRDOWN', 'BADGE', 'LAUNCH', 'HINT', 'SCROLLDELAY', 'RT', 'SCROLLWFM', 'SCROLLSTYLE',
        'SCROLL', 'GCN', 'NEWWIN', 'MONO', 'MAXDEFER', 'STATS', 'NOFLIP', 'SETTLE2', 'SCROLLDU', 'IMG', 'FLIPGAP', 'TOL', 'REAGL',
        'PACE', 'CLEAN', 'TURNHOLD', 'HOLD', 'SWIPE', 'P', 'D', 'D', 'P', 'P']
VALID_P = 0.0
NUMS = ['0', '1', '2', '3', '-1', '7', '50', '100', '255', '256', '999', '5000', '10000', '100000', '2147483647', '-2147483648',
        '99999999999', '1.5', 'x', '', 'a2', 'du', '0.0', 'nan', '1e9']


def rnd_arg(r):
    return r.choice(NUMS)


VALID = ['SCROLL 1', 'SCROLL 0', 'SCROLL 1', 'SCROLL 0', 'FAST 300', 'FAST 0', 'FREEZE 200', 'FREEZE 0', 'TOUCH', 'DIR 2', 'DIR 3', 'NEWWIN',
         'LAUNCH 1500', 'LAUNCH 0', 'HINT 400 40', 'H G', 'H F 0 0 600 800', 'H D 100 100 50 50', 'SWIPE 2 3', 'ANIM 1 2 6 50', 'ANIMHOLD 80', 'TURNHOLD 60',
         'SCROLLDELAY 300', 'SCROLLDELAY 0', 'SCROLLSTYLE 2', 'SCROLLSTYLE 1', 'SCROLLDU 200', 'SCROLLDU 0', 'CLEAN 300', 'CLEAN 0', 'QPASS 500', 'QPASS 0',
         'PACE 1', 'PACE 0', 'HOLD 70', 'HOLD 0', 'MAXDEFER 800', 'SET 1.3 3 4 0 0 120', 'SET 1.0 0 0 1 3 60 1 1', 'FLIPINPUT 1000', 'FLIPCOUNT 1', 'NOFLIP 500',
         'SETTLE2 20', 'GCN 5', 'REAGL 35', 'COLOR 0', 'COLOR 1', 'COLOR 2', 'REDRAW', 'FULL', 'BADGE tl', 'BADGE off', 'STATS', 'VERIFY']


def rnd_line(r):
    if r.random() < VALID_P:
        return r.choice(VALID)
    c = r.choice(CMDS)
    k = r.random()
    if c == 'D':
        return 'D %s %s %s %s %s' % (r.choice(['0', '10', '600', '1271', '1272', '16383', '-5', '20000']), r.choice(['0', '5', '800', '1695', '1696', '16383', '-1']),
                                   r.choice(['1', '50', '1272', '16384', '0', '-3']), r.choice(['1', '50', '1696', '16384', '0']), r.choice('AFDGRZ'))
    if c == 'P':
        return 'P %s %s %s' % (r.choice(['0', '1', '2', '3', '-1', '7']), r.choice(['0', '100', '1695', '5000', '-4']), r.choice(['10', '200', '1696', '9999', '3', '-2'])) if k < .6 \
            else 'P %s %s' % (r.choice(['0', '1', '2']), r.choice('AFDGRZ'))
    if k < .08:
        return c                                    # no argument
    if k < .12:
        return c + ' ' * r.randint(0, 3) + 'x' * r.randint(0, 40)
    return c + ' ' + ' '.join(rnd_arg(r) for _ in range(r.randint(1, 8))) if c not in ('H',) else 'H %s %s %s %s %s' % (r.choice('ADRGFZ'), rnd_arg(r), rnd_arg(r), rnd_arg(r), rnd_arg(r))


def run_one(binary, args, env_extra, seconds, seed):
    r = random.Random(seed)
    d = tempfile.mkdtemp(prefix='epdfz-')
    shm, fifo, ctl = os.path.join(d, 'fb'), os.path.join(d, 'epd.fifo'), os.path.join(d, 'ctl')
    os.mkdir(ctl)
    with open(shm, 'wb') as f:
        f.write(b'\xff' * PAGE * 2)
    os.mkfifo(fifo)
    log = open(os.path.join(d, 'log'), 'w+')
    env = dict(os.environ, ASAN_OPTIONS='detect_leaks=0:abort_on_error=0', UBSAN_OPTIONS='print_stacktrace=1', **env_extra)
    p = subprocess.Popen([binary, 'run', shm, fifo, ctl, '--w', str(W), '--h', str(H), '--mode', '3', '--scroll-delay', '300', '--clean', '400'] + args,
                         stderr=log, stdout=log, env=env)
    time.sleep(0.5)
    w = os.open(fifo, os.O_WRONLY | os.O_NONBLOCK)
    t_end = time.time() + seconds
    sent = 0
    with open(shm, 'r+b') as fb:
        while time.time() < t_end and p.poll() is None:
            k = r.random()
            if k < .35:                              # new picture content
                y0 = r.randint(0, H - 1)
                y1 = min(H, y0 + r.choice([4, 40, 300, H]))
                x0 = r.randint(0, W - 1)
                x1 = min(W, x0 + r.choice([8, 100, W]))
                v = r.choice([0, 255, 128, 77])
                for y in range(y0, y1, r.choice([1, 1, 3])):
                    fb.seek(((r.choice([0, 1]) * H + y) * W + x0) * 4)
                    fb.write(bytes([v, v, v, 255]) * (x1 - x0))
                fb.flush()
                data = 'P %d %d %d\n' % (r.choice([0, 1]), y0, y1)
            elif k < .45:
                try:
                    os.write(w, os.urandom(r.randint(1, 300)))
                except OSError:
                    pass
                continue
            elif k < .48:
                data = 'S' * r.randint(4000, 9000)     # over-long line without newline, then a newline later or never
                if r.random() < .5: data += '\n'
            else:
                data = '\n'.join(rnd_line(r) for _ in range(r.randint(1, 5))) + '\n'
            try:
                os.write(w, data.encode('latin1', 'replace'))
                sent += 1
            except BlockingIOError:
                time.sleep(0.01)
            except OSError:
                break
            time.sleep(r.choice([0, 0, 0.002, 0.02, 0.1, 0.3]))
    alive = p.poll() is None
    cpu = None
    if alive:
        try:
            os.write(w, b'\nSCROLL 0\nFREEZE 0\nFAST 0\nSCROLLSTYLE 1\nLAUNCH 0\n')
        except OSError:
            pass
        time.sleep(12)                                  # let every deadline run out (held frames, 10 s LAUNCH / FAST caps)

        def jiffies():
            with open('/proc/%d/stat' % p.pid) as f:
                s = f.read().rsplit(')', 1)[1].split()
            return int(s[11]) + int(s[12])
        try:
            j0 = jiffies(); time.sleep(2.0); j1 = jiffies()
            cpu = (j1 - j0) / os.sysconf('SC_CLK_TCK') / 2.0
        except (OSError, IndexError):
            alive = p.poll() is None
    try:
        os.write(w, b'\nQUIT\n')
    except OSError:
        pass
    try:
        p.wait(timeout=5)
    except subprocess.TimeoutExpired:
        p.kill()
    log.flush(); log.seek(0)
    txt = log.read()
    bad = [l for l in txt.splitlines() if 'AddressSanitizer' in l or 'runtime error' in l or 'ThreadSanitizer' in l]
    return alive, cpu, bad, txt, d, sent


def main():
    global VALID_P
    binary = sys.argv[1]
    if os.environ.get('FUZZ_VALID'): VALID_P = float(os.environ['FUZZ_VALID'])
    secs = float(sys.argv[2]) if len(sys.argv) > 2 else 15
    seed0 = int(sys.argv[3]) if len(sys.argv) > 3 else int(time.time()) % 100000
    sets = [([], {}), (['--rotate', '90', '--vw', '1200'], {}), (['--rotate', '180'], {}), (['--rotate', '270', '--vw', '1000'], {}), ([], {'STUB_COLOR': '1'}),
            (['--flash', '5', '--qpass', '800', '--settle', '80', '--pace', '1'], {})]
    fails = 0
    for i, (args, env) in enumerate(sets):
        seed = seed0 + i
        alive, cpu, bad, txt, d, sent = run_one(binary, args, env, secs, seed)
        ok = alive and not bad and (cpu is None or cpu < 0.05)
        print('%s run %d seed=%d args=%s env=%s sent=%d alive=%s idle_cpu=%s' % ('ok  ' if ok else 'FAIL', i, seed, ' '.join(args), env, sent, alive, cpu))
        for l in bad[:5]:
            print('     ' + l)
        if not ok:
            fails += 1
            print('     log kept in', d)
        else:
            subprocess.call(['rm', '-rf', d])
    sys.exit(1 if fails else 0)


main()
