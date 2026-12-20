#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
"""trace_host.py -- the host of the trace units: find them, arm, trigger, read, write VCD or CSV.  Python 3.8, no packages.

  trace_host.py LINK [-m MANIFEST] info
  trace_host.py LINK -m MANIFEST capture [--when UNIT.SIGNAL=VALUE ...] [--post UNIT=ROWS ...] [--force SECONDS]
                                         [--trigger UNIT=FILE ...] [--only UNIT,...] [--vcd FILE] [--csv FILE] [--raw FILE]
  trace_host.py --from FILE [--vcd FILE] [--csv FILE]

  LINK      --serial /dev/ttyUSB0[:BAUD], or --run 'COMMAND' (a program whose stdin and stdout are the line)
  --when    the trigger: all conditions of a unit in one clock.  VALUE decimal, 0x.., 0b..; an x digit in 0x / 0b is
            don't care.  A unit without one triggers on its `trig` input alone
  --trigger a trigger in Verilog for a unit with a loadable one (state machines, counts, which rows to keep): see
            trigger.py; comments in the file say what its inputs are:
                // match 0: pc=0x00001xxx we=1       m[0] is 1 when all of these hold, up to match 3
                // count 199                         what `ld` loads; z comes after that many `dec`
  --post    rows after the trigger (half the depth when not given)
  --raw     the capture as it came over the line, with the signals' names: JSON, a unit's frames in hex, compressed if
            the unit compresses.  --from reads it back and needs no board

The manifest names the signals, lowest bits of `row` first:
  {"rck_hz": 100000000, "units": [{"name": "core", "id": 10, "signals": [{"name": "pc", "width": 32}, ...]}, ...]}
"units" may stand in any order: a unit is found by its id.
"""
import argparse, json, os, re, select, shlex, subprocess, sys, time

INFO, LOAD, ARM, FORCE, DISARM, SEND = range(6)
R_INFO, R_HEAD, R_DATA, R_ERROR = 0x10, 0x11, 0x12, 0x13
ERRORS = {1: 'unknown command', 2: 'the unit is armed', 3: 'the unit is not armed, or holds nothing', 4: 'wrong length or range'}


HERE = os.path.dirname(os.path.abspath(__file__))
sys.path += [HERE, os.path.join(HERE, '..', 'nano')]
import trigger as nano                                                                # noqa: E402


class TraceError(Exception):
    pass


# ── the line: SLIP frames with a CRC-16 ──
def crc16(b):
    c = 0xFFFF
    for x in b:
        c ^= x << 8
        for _ in range(8):
            c = (c << 1 ^ 0x1021) & 0xFFFF if c & 0x8000 else c << 1 & 0xFFFF
    return c


def slip(frame):
    c = crc16(frame)
    return b'\xC0' + (bytes(frame) + bytes([c >> 8, c & 255])).replace(b'\xDB', b'\xDB\xDD').replace(b'\xC0', b'\xDB\xDC') + b'\xC0'


class Line:
    """bytes in and out of a pair of file descriptors, frames in and out of the bytes"""
    def __init__(self, rfd, wfd):
        self.r, self.w, self.buf, self.q, self.damaged = rfd, wfd, b'', [], 0

    def send(self, frame):
        b = slip(frame)
        while b:
            b = b[os.write(self.w, b):]

    def recv(self, timeout):
        end = time.monotonic() + timeout
        while not self.q:
            left = end - time.monotonic()
            if left <= 0 or not select.select([self.r], [], [], left)[0]:
                return None
            b = os.read(self.r, 65536)
            if not b:
                raise TraceError('the link has closed')
            *whole, self.buf = (self.buf + b).split(b'\xC0')
            for f in whole:
                f = f.replace(b'\xDB\xDC', b'\xC0').replace(b'\xDB\xDD', b'\xDB')
                if len(f) >= 4 and crc16(f) == 0:
                    self.q.append(f[:-2])
                elif f:
                    self.damaged += 1
        return self.q.pop(0)


def open_serial(spec):
    import termios
    dev, _, baud = spec.partition(':')
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY)
    a = termios.tcgetattr(fd)
    speed = getattr(termios, 'B' + (baud or '115200'), None)
    if speed is None:
        raise TraceError(f'no such baud rate: {baud}')
    a[0], a[1], a[2], a[3] = 0, 0, termios.CS8 | termios.CREAD | termios.CLOCAL, 0
    a[4] = a[5] = speed
    a[6][termios.VMIN], a[6][termios.VTIME] = 1, 0
    termios.tcsetattr(fd, termios.TCSANOW, a)
    termios.tcflush(fd, termios.TCIOFLUSH)
    return Line(fd, fd)


def le(b, at, n):
    return int.from_bytes(b[at:at + n], 'little')


def ungray(g):
    for k in (16, 8, 4, 2, 1):
        g ^= g >> k
    return g


class Unit:
    def __init__(self, pos, f):
        self.info = bytes(f)
        self.pos, self.version, self.id, self.w = pos, f[2], le(f, 3, 4), le(f, 7, 2)
        self.depth, self.trig, self.comp, self.state = 1 << f[9], f[10] & 15, f[10] >> 4, f[11]
        self.rb = (self.w + 7) // 8
        self.qb = self.rb if self.comp == 0 else self.rb + 1 + max(4, (self.rb + 9) // 8) + (3, 6)[self.comp - 1]          # bytes of a RAM word
        self.name, self.signals = f'unit{pos}', [{'name': 'row', 'width': self.w}]
        self.head, self.data, self.rows = None, {}, None


def set_head(u, f):
    u.hframe = f
    u.head = dict(ext=f[19:], forced=f[2] & 1, rows=le(f, 3, 2), trow=le(f, 5, 2), t0=ungray(le(f, 7, 4)), cyc=le(f, 11, 4), t1=ungray(le(f, 15, 4)))


class Ring:
    """the units on a link; `units` in the order of the ring"""
    def __init__(self, line, timeout=1.0, tries=4):
        self.line, self.timeout, self.tries, self.later = line, timeout, tries, []
        for _ in range(tries):
            line.send([0x7F, INFO])
            end = time.monotonic() + timeout
            while (f := line.recv(max(0, end - time.monotonic()))):
                if f[1] == INFO and f[0] < 0x80:
                    self.n = 0x7F - f[0]
                    self.units = [Unit(k, self.ask(k, [INFO], R_INFO)) for k in range(self.n)]
                    return
        raise TraceError('no answer on the link')

    def frame(self, timeout):
        """the next answer as (unit position, frame)"""
        while (f := self.line.recv(timeout)):
            if f[0] >= 0x80:
                return self.n - 1 - (f[0] & 0x7F), f
        return None, None

    def ask(self, pos, body, answer):
        """a command answered by a frame `answer`, repeated when nothing comes; HEAD and DATA that pass by are kept"""
        for _ in range(self.tries):
            self.line.send([pos, *body])
            end = time.monotonic() + self.timeout
            while (left := end - time.monotonic()) > 0:
                p, f = self.frame(left)
                if f is None:
                    break
                if p == pos and f[1] == R_ERROR and f[3] == body[0]:
                    raise TraceError(f'unit {pos}: {ERRORS.get(f[2], f[2])}')
                if p == pos and f[1] == answer:
                    return f
                self.later.append((p, f))
        raise TraceError(f'unit {pos} does not answer')

    def state(self, u):
        u.state = self.ask(u.pos, [INFO], R_INFO)[11]
        return u.state

    def command(self, u, body, done):
        """a command without an answer: sent until the unit's state says it has arrived"""
        for _ in range(self.tries):
            self.line.send([u.pos, *body])
            if done(self.state(u)):
                return
        raise TraceError(f'{u.name}: the command is not taken')

    def arm(self, u, settings, post):
        self.command(u, [DISARM], lambda s: not s & 1)
        self.later = [x for x in self.later if x[0] != u.pos]
        u.head, u.data, u.rows = None, {}, None
        self.line.send([u.pos, LOAD, *settings])
        self.command(u, [ARM, *post.to_bytes(4 if u.comp else 2, 'little')], lambda s: s & 1)

    def collect(self, units, force_after=None, wait=None):
        """HEAD and rows of every unit in `units`; what was lost on the line is asked for again"""
        open_ = {u.pos: u for u in units}
        t0 = last = time.monotonic()
        forced = False
        while open_:
            if self.later:
                p, f = self.later.pop(0)
            else:
                p, f = self.frame(self.timeout / 2)
            now = time.monotonic()
            if f is None:
                if force_after is not None and not forced and now - t0 > force_after:
                    forced = True
                    for u in open_.values():
                        if u.head is None:
                            self.line.send([u.pos, FORCE])
                for u in list(open_.values()):
                    if now - last < self.timeout:
                        break
                    if u.head is not None or self.state(u) & 8:
                        miss = next((k for k in range(u.head['rows'] if u.head else 1) if k not in u.data), 0)
                        self.line.send([u.pos, SEND, *miss.to_bytes(2, 'little')])
                last = now if now - last >= self.timeout else last
                if wait is not None and now - t0 > wait:
                    raise TraceError('no trigger in ' + ', '.join(u.name for u in open_.values()))
                continue
            last = now
            u = open_.get(p)
            if u is None:
                continue
            if f[1] == R_HEAD:
                set_head(u, bytes(f))
            elif f[1] == R_DATA and u.head is not None:
                first = le(f, 2, 2)
                for k, i in enumerate(range(4, len(f), u.qb)):
                    u.data[first + k] = f[i:i + u.qb]
            if u.head is not None and len(u.data) >= u.head['rows']:
                del open_[p]


# ── what was captured, with times ──
def blocks(u):
    """compression: the bytes of each block, oldest first"""
    h, n = u.head, u.depth // 8
    for k in range(h['rows'] // n):
        used = le(h['ext'], 4 + 2 * ((h['trow'] + k) % 8), 2)
        yield b''.join(u.data[k * n + i] for i in range(used))


def undelta(blks, rb):
    """(cycle, row) of each row in blocks of records: the reverse of the hardware's compression"""
    out, r1 = [], rb + 1
    mb = (r1 + 8) // 8
    cyc, rec = 0, None

    def put(x):
        nonlocal cyc, rec
        cyc, rec = cyc + x[0] + 1, x
        hist.append(x)
        out.append((cyc & 0xFFFFFFFF, le(x, 1, rb)))

    def counted(b, p):
        """a token that is no record: carried out; the place behind it"""
        nonlocal cyc
        d = 1
        if b[p] == 2:
            d, p = le(b, p + 1, 2), p + 3
        kind, n = b[p] & 2, b[p] >> 2
        n, p = (le(b, p + 1, 2), p + 3) if n == 63 else (n, p + 1)
        if rec is not None:
            for _ in range(n):
                if kind:
                    cyc += 256
                else:
                    put(hist[-d])
        return p
    hist = []
    for b in blks:
        key = le(b, 0, 4)
        p = counted(b, 4)                                         # what was pending when the block before was left
        if rec is not None and (cyc + b[p] + 1) & 0xFFFFFFFF != key:
            raise TraceError('two blocks do not fit together')
        hist, cyc = [], key - b[p] - 1
        put(b[p:p + r1])
        p += r1
        while p < len(b) and b[p]:
            if b[p] & 1:
                m, x = le(b, p, mb) >> 1, bytearray(rec)
                p += mb
                for i in range(r1):
                    if m >> i & 1:
                        x[i] = b[p]
                        p += 1
                put(bytes(x))
            else:
                p = counted(b, p)
    return out


def rows_of(u):
    """(cycle, row) of every row, the oldest first, and the index of the trigger's (None: forced)"""
    if u.rows is None:
        h = u.head
        if u.comp == 0:
            r = [(k, le(u.data[k], 0, u.rb)) for k in range(h['rows'])]
            u.rows = [(h['cyc'] - len(r) + k, x) for k, x in r], None if h['forced'] else h['trow']
        else:
            r = undelta(blocks(u), u.rb)
            after = le(h['ext'], 0, 4)
            u.rows = r, None if h['forced'] else len(r) - 1 - after
    return u.rows


def times_of(u, rck_hz):
    """the domain's clock period, and the time of each row, in seconds on the readout clock's counter.  Plain rows carry no
    cycle: with `en` in use their times are those of a domain that keeps every clock"""
    h = u.head
    period = ((h['t1'] - h['t0']) & 0xFFFFFFFF) / h['cyc'] / rck_hz if h['cyc'] else 0
    return period, [h['t1'] / rck_hz - ((h['cyc'] - 1 - c) & 0xFFFFFFFF) * period for c, _ in rows_of(u)[0]]


def split(u, row):
    out, at = [], 0
    for s in u.signals:
        out.append(row >> at & (1 << s['width']) - 1)
        at += s['width']
    return out


def write_raw(path, units, rck_hz):
    """what came over the line, as small as it is: INFO, HEAD and the buffer's words (with compression the used ones)"""
    out = []
    for u in units:
        n = u.depth // 8
        used = lambda i: u.comp == 0 or i % n < le(u.head['ext'], 4 + 2 * ((u.head['trow'] + i // n) % 8), 2)
        out.append(dict(name=u.name, signals=u.signals, pos=u.pos, info=u.info.hex(), head=u.hframe.hex(),
                        words=''.join(u.data[i].hex() for i in range(u.head['rows']) if used(i))))
    with open(path, 'w') as f:
        json.dump(dict(format='trace-raw 1', rck_hz=rck_hz, units=out), f, indent=1)


def read_raw(path):
    """(units, rck_hz) of a file of write_raw, ready for rows_of, write_csv, write_vcd"""
    j, units = json.load(open(path)), []
    if j.get('format') != 'trace-raw 1':
        raise TraceError(f'{path}: not a trace of --raw')
    for e in j['units']:
        u = Unit(e['pos'], bytes.fromhex(e['info']))
        u.name, u.signals = e['name'], e['signals']
        set_head(u, bytes.fromhex(e['head']))
        n, b, at = u.depth // 8, bytes.fromhex(e['words']), 0
        for i in range(u.head['rows']):
            if u.comp == 0 or i % n < le(u.head['ext'], 4 + 2 * ((u.head['trow'] + i // n) % 8), 2):
                u.data[i], at = b[at:at + u.qb], at + u.qb
        units.append(u)
    return units, j['rck_hz']


def write_csv(path, units, rck_hz):
    with open(path, 'w') as f:
        f.write('unit,time_ns,trigger,' + 'signal=value...\n')
        ev = [(t, u.name, k == rows_of(u)[1], split(u, r), u) for u in units for k, (t, (_, r)) in enumerate(zip(times_of(u, rck_hz)[1], rows_of(u)[0]))]
        t0 = min((e[0] for e in ev), default=0)
        for t, n, trg, v, u in sorted(ev, key=lambda e: (e[0], e[1])):
            f.write(f'{n},{(t - t0) * 1e9:.2f},{int(trg)},' + ','.join(f"{s['name']}={x:#x}" for s, x in zip(u.signals, v)) + '\n')


def write_vcd(path, units, rck_hz):
    code = iter(f'{chr(33 + k % 94)}{chr(33 + k // 94)}' for k in range(94 * 94))
    ids, ev = {}, []
    for u in units:
        ids[u.name] = [next(code) for _ in u.signals] + [next(code)]
        old = [None] * len(u.signals)
        trow = rows_of(u)[1]
        for k, (t, (_, r)) in enumerate(zip(times_of(u, rck_hz)[1], rows_of(u)[0])):
            v = split(u, r)
            ch = [f'b{x:b} {ids[u.name][j]}' if s['width'] > 1 else f'{x}{ids[u.name][j]}' for j, (s, x) in enumerate(zip(u.signals, v)) if x != old[j]]
            hit = k == trow
            if k == 0 or hit or k - 1 == trow:
                ch.append(f'{int(hit)}{ids[u.name][-1]}')
            if ch:
                ev.append((t, ch))
            old = v
    ev.sort(key=lambda e: e[0])
    t0 = ev[0][0] if ev else 0
    with open(path, 'w') as f:
        f.write('$timescale 1ps $end\n')
        for u in units:
            f.write(f'$scope module {u.name} $end\n')
            for s, c in zip(u.signals, ids[u.name]):
                f.write(f"$var wire {s['width']} {c} {s['name']}" + (f" [{s['width'] - 1}:0]" if s['width'] > 1 else '') + ' $end\n')
            f.write(f'$var wire 1 {ids[u.name][-1]} triggered $end\n$upscope $end\n')
        f.write('$enddefinitions $end\n')
        now = None
        for t, ch in ev:
            ps = round((t - t0) * 1e12)
            if ps != now:
                f.write(f'#{ps}\n')
                now = ps
            f.write('\n'.join(ch) + '\n')


# ── the command line ──
def number(s, width):
    """value and mask of a pattern"""
    t = s.lower().replace('_', '')
    if t[:2] in ('0x', '0b') and 'x' in t[2:]:
        b = 4 if t[1] == 'x' else 1
        v = int(t[2:].replace('x', '0'), 1 << b)
        m = sum((0 if c == 'x' else (1 << b) - 1) << b * k for k, c in enumerate(reversed(t[2:]))) | ((1 << width) - 1) & ~((1 << b * len(t[2:])) - 1)
    else:
        v, m = int(t, 0), (1 << width) - 1
    if v >> width:
        raise TraceError(f'{s} does not fit {width} bits')
    return v, m & (1 << width) - 1


def condition(u, pairs):
    """value and mask over the unit's row of (signal, pattern) pairs"""
    value = mask = 0
    for sn, pat in pairs:
        at = 0
        for s in u.signals:
            if s['name'] == sn:
                break
            at += s['width']
        else:
            raise TraceError(f'{u.name} has no signal {sn}')
        v, m = number(pat, s['width'])
        if mask >> at & m & ((value >> at) ^ v):
            raise TraceError(f'{u.name}.{sn}: two values at once')
        value, mask = value | v << at, mask | m << at
    return value, mask


def settings(u, when, file):
    """the bytes of LOAD: a value and mask, or for a loadable trigger four of them, the count and the configuration"""
    def vm(p):
        return b''.join(x.to_bytes(u.rb, 'little') for x in p)
    if u.trig == 0:
        if file:
            raise TraceError(f'{u.name} has no loadable trigger')
        return vm(condition(u, when))
    if file is None:                                              # the conditions in one clock, with the `trig` input
        m, count = [condition(u, when)] + [(0, 0)] * 3, 0
        word, n = nano.pack(nano.configure({'l0_0': (0x8888, ['m[0]', 'x'])}, dict(trig='f0_0', store='1', ld=None, dec=None)))
    else:
        if when:
            raise TraceError(f'{u.name}: --when or --trigger')
        txt, m, count = open(file).read(), [(0, 0)] * 4, 0
        for k, body in re.findall(r'(?m)^\s*//\s*match\s+(\d+)\s*:(.*)$', txt):
            if int(k) > 3:
                raise TraceError(f'{file}: match {k}: there are 0 to 3')
            m[int(k)] = condition(u, [w.split('=', 1) for w in body.split() if '=' in w])
        for c in re.findall(r'(?m)^\s*//\s*count\s+(\w+)\s*$', txt):
            count = int(c, 0)
        if count > 0xFFFF:
            raise TraceError(f'{file}: the count has 16 bits')
        try:
            word = int(nano.compile_trigger(file)['config'], 16)
        except (nano.Misfit, OSError) as e:
            raise TraceError(f'{file}: {e}')
    return b''.join(vm(x) for x in m) + count.to_bytes(2, 'little') + word.to_bytes(53, 'little')


def name_units(ring, man):
    by = {u['id']: u for u in man['units']}
    if len(by) != len(man['units']):
        raise TraceError('two units of the manifest have the same id')
    for u in ring.units:
        m = by.get(u.id)
        if m is None:
            raise TraceError(f'unit {u.pos} has id {u.id:#x}, which the manifest does not have: another design?')
        w = sum(s['width'] for s in m['signals'])
        if w != u.w and not (u.comp and w < u.w):                 # a compressing unit pads its rows
            raise TraceError(f"{m['name']}: {w} bits in the manifest, {u.w} in the hardware")
        u.name, u.signals = m['name'], m['signals']


def main(argv=None):
    ap = argparse.ArgumentParser(usage=__doc__, add_help=True)
    ap.add_argument('--serial'); ap.add_argument('--run'); ap.add_argument('-m', '--manifest'); ap.add_argument('--timeout', type=float, default=1.0)
    ap.add_argument('what', nargs='?', choices=['info', 'capture'])
    ap.add_argument('--when', action='append', default=[]); ap.add_argument('--post', action='append', default=[]); ap.add_argument('--force', type=float)
    ap.add_argument('--trigger', action='append', default=[]); ap.add_argument('--wait', type=float); ap.add_argument('--only'); ap.add_argument('--vcd'); ap.add_argument('--csv'); ap.add_argument('--raw'); ap.add_argument('--from', dest='source')
    a = ap.parse_args(argv)
    proc = None
    try:
        if a.source:
            units, hz = read_raw(a.source)
            for u in units:
                r, trow = rows_of(u)
                print(f"{u.name}: {len(r)} rows, {'forced' if trow is None else f'trigger at row {trow}'}")
            if a.csv:
                write_csv(a.csv, units, hz)
            if a.vcd:
                write_vcd(a.vcd, units, hz)
            return 0
        if a.what is None:
            raise TraceError('info or capture')
        if a.run:
            proc = subprocess.Popen(shlex.split(a.run), stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0)
            line = Line(proc.stdout.fileno(), proc.stdin.fileno())
        elif a.serial:
            line = open_serial(a.serial)
        else:
            raise TraceError('--serial or --run')
        ring = Ring(line, a.timeout)
        man = json.load(open(a.manifest)) if a.manifest else {}
        if man:
            name_units(ring, man)
        if a.what == 'info':
            for u in ring.units:
                print(f'{u.pos}: {u.name}, id {u.id:#010x}, {u.w} bits x {u.depth}, trigger {u.trig}, compression {u.comp}, state {u.state}')
            return 0
        by = {u.name: u for u in ring.units}

        def unit(n):
            if n not in by:
                raise TraceError(f'no unit {n}: ' + ', '.join(by))
            return by[n]
        use = [unit(n) for n in a.only.split(',')] if a.only else ring.units
        cond, files = {u.name: [] for u in use}, {}
        for c in a.when:
            l, _, v = c.partition('=')
            un, _, sn = l.partition('.')
            if unit(un).name not in cond:
                raise TraceError(f'{un} is not among --only')
            cond[un].append((sn, v))
        for c in a.trigger:
            un, _, f = c.partition('=')
            files[unit(un).name] = f
        load = {u.name: settings(u, cond[u.name], files.get(u.name)) for u in use}
        post = {u.name: u.depth // 2 for u in use}
        for p in a.post:
            n, _, v = p.partition('=')
            post[unit(n).name] = int(v, 0)
        for u in use:
            ring.arm(u, load[u.name], post[u.name])
        ring.collect(use, a.force, a.wait)
        hz = man.get('rck_hz', 1e9)
        for u in use:
            per, _ = times_of(u, hz)
            r, trow = rows_of(u)
            how = 'forced' if trow is None else f'trigger at row {trow}'
            if u.comp:
                how += f", {len(r) * u.w / (u.head['rows'] * u.qb * 8):.1f} x the buffer's bits"
            print(f"{u.name}: {len(r)} rows, {how}" + (f', clock {1e-6 / per:.3f} MHz' if per and man.get('rck_hz') else ''))
        if a.csv:
            write_csv(a.csv, use, hz)
        if a.vcd:
            write_vcd(a.vcd, use, hz)
        if a.raw:
            write_raw(a.raw, use, hz)
        if line.damaged:
            print(f'{line.damaged} damaged frames on the line, asked for again')
        return 0
    except (TraceError, OSError) as e:
        print(f'trace_host: {e}', file=sys.stderr)
        return 1
    finally:
        if proc:
            proc.kill()


if __name__ == '__main__':
    sys.exit(main())
