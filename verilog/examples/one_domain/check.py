#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
"""check.py FILE.csv MHZ -- a capture of this example, every row: a row a clock, enable one clock in 16, the counter up by one
in the clock after it, signal0 toggling every 4 counts, the trigger at counter 0x40, the clock MHZ within 1 %"""
import sys
rows = []
for l in open(sys.argv[1]).read().splitlines()[1:]:
    u, t, trg, *v = l.split(',')
    rows.append((float(t), int(trg), {k: int(x, 16) for k, x in (y.split('=') for y in v)}))
trow = [i for i, r in enumerate(rows) if r[1]]
# a trigger soon after the start is taken: then there are fewer rows before it, down to none
assert len(trow) == 1 and len(rows) >= 100, f'{len(rows)} rows, trigger at {trow}'
ns = (rows[-1][0] - rows[0][0]) / (len(rows) - 1)
last = None
for i, ((t, _, p), (t2, _, q)) in enumerate(zip(rows, rows[1:])):
    assert abs(t2 - t - ns) < .02 * ns + .02, f'row {i + 1}: {t2 - t:.2f} ns after the row before, not {ns:.2f}'
    assert q['counter'] == (p['counter'] + p['enable']) % 256, f'row {i + 1}: counter {q["counter"]:#x} after {p}'
    assert q['signal0'] == p['signal0'] ^ (p['enable'] and p['counter'] % 4 == 3), f'row {i + 1}: signal0'
    if p['enable']:
        assert last is None or i - last == 16, f'row {i}: enable after {i - last} clocks'
        last = i
mhz = float(sys.argv[2])
assert abs(1000 / ns - mhz) < .01 * mhz, f'{1000 / ns:.3f} MHz, not {mhz}'
trig = [r[2]['counter'] for r in rows if r[1]]
assert trig == [0x40], f'trigger at {trig}'
print(f'check ok: {len(rows)} rows, {1000 / ns:.2f} MHz, {sum(r[2]["enable"] for r in rows)} enables')
