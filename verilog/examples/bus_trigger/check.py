#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
"""check.py FILE.csv after10|noanswer|third_late -- a capture of this example: every request answered as the bus promises, and the
trigger exactly 10 clocks after the start of a request to 0x10; with the other two, without an answer until
then"""
import sys
rows, trig = [], None
for l in open(sys.argv[1]).read().splitlines()[1:]:
    u, t, trg, *v = l.split(',')
    if int(trg):
        trig = len(rows)
    rows.append((float(t), {k: int(x, 16) for k, x in (y.split('=') for y in v)}))
ns = (rows[-1][0] - rows[0][0]) / (len(rows) - 1)
assert abs(ns - 20) < .4, f'{ns:.2f} ns a clock'
reqs, start = [], None                                        # (first row, address, clocks to the answer)
for i, ((ta, a), (tb, b)) in enumerate(zip(rows, rows[1:])):
    assert abs(tb - ta - ns) < .5, f'row {i + 1}: not the next clock'
    if b['valid'] and not a['valid']:
        start = i + 1
    if b['ready']:
        assert b['valid'] and b['data'] == b['addr'] ^ 0xA5, f'row {i + 1}: {b}'
        if start is not None:
            reqs.append((start, b['addr'], i + 1 - start))
late = [r for r in reqs if r[2] != 3]
assert all(a == 0x10 and n == 14 for _, a, n in late), f'late answers: {late}'
assert all(y[1] == (x[1] + 1) % 32 for x, y in zip(reqs, reqs[1:])), 'the addresses are not in turn'
at = trig - 10
# (a capture started in the middle of such a request counts from its own start)
assert at == 0 and rows[0][1]['valid'] and rows[0][1]['addr'] == 0x10 or at >= 1 and rows[at][1]['valid'] and rows[at][1]['addr'] == 0x10 and not rows[at - 1][1]['valid'], f'no request to 0x10 starts 10 clocks before the trigger: {rows[at]}'
seen = any(r[1]['ready'] for r in rows[at:trig + 1])
if sys.argv[2] != 'after10':
    assert not seen, 'there was an answer'
    assert at == 0 or [r for r in late if r[0] == at], 'the late answer is not in the capture'
f = rows[trig][1]['faults']
print(f'check ok: {len(rows)} rows, {len(reqs)} requests, {len(late)} late; the trigger 10 clocks after the request' + ('' if seen else f', no answer until then, fault {f}'))
