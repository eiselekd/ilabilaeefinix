#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
"""check.py FILE.csv -- a capture of this example, every row of both domains: slow's count up by one a clock, wrap after
0xFFF; fast's count up in the clock after a `run`, run 24 clocks of 32; the rates 30 and 50 MHz within 0.5 %; both on one
time axis: the same event within 0.25 us"""
import sys
U = {}
for l in open(sys.argv[1]).read().splitlines()[1:]:
    u, t, trg, *v = l.split(',')
    U.setdefault(u, []).append((float(t), int(trg), {k: int(x, 16) for k, x in (y.split('=') for y in v)}))
for u, mhz in (('slow', 30), ('fast', 50)):
    r = U[u]; ns = (r[-1][0] - r[0][0]) / (len(r) - 1)
    assert len(r) >= 500 and abs(1000 / ns - mhz) < .005 * mhz, f'{u}: {len(r)} rows, {1000 / ns:.3f} MHz'
    for i, ((t, _, p), (t2, _, q)) in enumerate(zip(r, r[1:])):
        assert abs(t2 - t - ns) < .02 * ns + .02, f'{u} row {i + 1}: a gap'
        if u == 'slow':
            assert q['count'] == (p['count'] + 1) % 4096 and q['wrap'] == (p['count'] == 4095), f'slow row {i + 1}: {q} after {p}'
        else:
            assert q['count'] == (p['count'] + p['run']) % 256, f'fast row {i + 1}: {q} after {p}'
    print(f'{u}: {len(r)} rows ok, {1000 / ns:.3f} MHz, {r[0][0] / 1000:.1f} .. {r[-1][0] / 1000:.1f} us')
runs = ''.join(str(x[2]['run']) for x in U['fast']).strip('1').strip('0')
assert all(len(x) == 24 for x in runs.split('0') if x) and all(len(x) == 8 for x in runs.split('1') if x), 'fast: run is not 24 of 32'
a, b = ([x[0] for x in U[u] if x[1]] for u in ('slow', 'fast'))
assert len(a) == len(b) == 1 and abs(a[0] - b[0]) < 250, f'the event at {a} and {b} ns'
print(f'check ok: the event in both, {b[0] - a[0]:+.0f} ns apart')
