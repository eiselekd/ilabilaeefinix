#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
"""trigger.py TRIGGER.v [-o OUT.json] [--gowin CHIPDIR] -- a trigger in Verilog to the nano FPGA's configuration.

  module trigger(input ck, input [3:0] m, input x, input z, output trig, output store, output ld, output dec);
    m: the matches, x: the unit's `trig` input, z: the counter is 0
    trig: this row is the trigger's; store: keep this row; ld, dec: load the counter, count down; all for the clock of m
    state starts at 0 when the unit is armed and is clocked by ck, rising; there is no reset

yosys maps it to LUT4 and flip-flops; the placer here gives every LUT its column; since every sink sees every source that is
allowed, that is also the routing, and the configuration follows.  --gowin is a check for developers: the same placed
netlist goes through nextpnr-himbaechel and gowin_pack for a chip database of this fabric in CHIPDIR, the configuration is read back out of the bitstream,
and the two must be equal.
"""
import argparse, json, os, re, subprocess, sys, tempfile

COLUMNS = [(8, 0), (4, 4)]
INPUTS = [f'm[{k}]' for k in range(4)] + ['x', 'z']
OUTPUTS = ['trig', 'store', 'ld', 'dec']
QS = [f'q{c}_{i}' for c, (_, f) in enumerate(COLUMNS) for i in range(f)]
FS = [[f'f{c}_{i}' for i in range(n)] for c, (n, _) in enumerate(COLUMNS)]


class Misfit(Exception):
    pass


def sources(sink):
    """what a sink's mux sees, in the order of its choices (the first is choice 1)"""
    if sink in ('ld', 'dec'):                                     # in the counter's loop: the first column only
        return INPUTS + QS + FS[0] + ['1']
    if sink in OUTPUTS:
        return INPUTS + QS + sum(FS, []) + ['1']
    return INPUTS + QS + sum(FS[:int(sink[1])], [])


RECIPES = ['abc -lut 4', 'abc -lut 4 -script +strash;ifraig;scorr;dch,-f;if,-K,4;mfs2', 'opt -full; abc -g AND,XOR,MUX; abc -lut 4 -script +strash;dch;if,-K,4,-a',
           'fsm -nomap; fsm_recode -encoding binary; fsm_map; techmap; abc -lut 4']


def synth(path, yosys, recipe):
    with tempfile.TemporaryDirectory() as t:
        out = os.path.join(t, 'n.json')
        pre, _, post = recipe.rpartition('abc -lut 4')
        r = subprocess.run([yosys, '-q', '-p', f'read_verilog {path}; hierarchy -check -top trigger; proc; flatten; setundef -init -zero; '
                            f'{pre if "fsm" in pre else ""} synth -top trigger; dfflegalize -cell $_DFF_P_ 0; {"" if "fsm" in pre else pre} abc -lut 4{post}; opt_clean; write_json {out}'],
                           capture_output=True, text=True)
        if r.returncode:
            raise Misfit('yosys: ' + next((l for l in (r.stdout + r.stderr).splitlines() if 'ERROR' in l), 'failed'))
        return json.load(open(out))['modules']['trigger']


def fitted(path, yosys):
    """the first recipe whose result fits"""
    why = None
    for r in RECIPES:
        try:
            return place(synth(path, yosys, r))
        except Misfit as e:
            why = why or e
            if 'yosys' in str(e) and r == RECIPES[0]:
                break
    raise why


def place(mod):
    """{lut place: (truth table, [source of each pin])}, {output: source}"""
    bit = {}                                                  # net bit -> what drives it
    for n, p in mod['ports'].items():
        if p['direction'] == 'input':
            for k, b in enumerate(p['bits']):
                bit[b] = ('in', n if len(p['bits']) == 1 else f'{n}[{k}]')
    luts, ffs = {}, {}
    for c in mod['cells'].values():
        con = c['connections']
        if c['type'] == '$lut':
            tab = int(c['parameters']['LUT'], 2)
            luts[con['Y'][0]] = (tab, con['A'])
            bit[con['Y'][0]] = ('lut', con['Y'][0])
        elif c['type'] == '$_DFF_P_':
            if bit.get(con['C'][0]) != ('in', 'ck'):
                raise Misfit('a flip-flop on another clock than ck')
            ffs[con['Q'][0]] = con['D'][0]
            bit[con['Q'][0]] = ('ff', con['Q'][0])
        else:
            raise Misfit(f"a cell {c['type']}: not in this fabric (an asynchronous reset, a latch, a memory?)")
    # ld and dec take one LUT: a chain of LUTs over at most 4 sources is folded into one
    def cone(b):
        return set().union(*(cone(x) for x in luts[b][1])) if b in luts else {b}

    def value(b, env):
        return env[b] if b not in luts else luts[b][0] >> sum(value(x, env) << k for k, x in enumerate(luts[b][1])) & 1
    ends = {o: mod['ports'][o]['bits'][0] for o in OUTPUTS if o in mod['ports']}
    for o in ('ld', 'dec'):
        b = ends.get(o)
        if b in luts and any(x in luts for x in luts[b][1]) and len(cone(b)) <= 4:
            src_ = sorted(cone(b), key=str)
            tab = sum(value(b, {x: k >> i & 1 for i, x in enumerate(src_)}) << k for k in range(1 << len(src_)))
            luts[(o, b)] = (tab, src_)
            bit[(o, b)] = ('lut', (o, b))
            ends[o] = (o, b)
    while True:                                               # LUTs that nobody reads any more
        read = {x for _, p in luts.values() for x in p} | set(ffs.values()) | set(ends.values())
        if read >= set(luts):
            break
        for b in set(luts) - read:
            del luts[b]
    qof = {q: QS[i] for i, q in enumerate(ffs)} if len(ffs) <= len(QS) else None
    if qof is None:
        raise Misfit(f'{len(ffs)} flip-flops, the fabric has {len(QS)}')

    def reads(b):
        return [x for x in luts[b][1] if x in luts]
    level = {}

    def lev(b):
        if b not in level:
            level[b] = 1 + max([lev(x) for x in reads(b)], default=0)
        return level[b]
    if max([lev(b) for b in luts], default=0) > len(COLUMNS):
        raise Misfit(f'{max(level.values())} LUTs one behind the other, the fabric has {len(COLUMNS)}')
    at, conf = {}, {}                                         # (net, column) -> place
    free = [list(range(n)) for n, _ in COLUMNS]

    def src(b, col):
        """the source name of net bit b for a sink of column `col`"""
        if b in ('0', '1', 'x', 'z'):
            raise Misfit('a constant at a LUT')
        k, n = bit[b]
        return n if k == 'in' else qof[n] if k == 'ff' else f'f{at[(n, 0)]}'.replace('l', '')

    def put(b, col, i):
        free[col].remove(i)
        at[(b, col)] = f'l{col}_{i}'
    loop = {ends[o] for o in ('ld', 'dec') if o in ends} & set(luts)
    if any(lev(b) > 1 for b in loop):
        raise Misfit('ld and dec are functions of at most 4 of: matches, x, z, flip-flops')
    need0 = {x for b in luts for x in reads(b)} | loop         # read by a LUT, or ld / dec: in the first column
    wide = {b for b in luts if lev(b) == 2}                   # behind a LUT: in the second
    for i, (q, d) in enumerate(ffs.items()):                  # a flip-flop's LUT stands in front of it; anything else goes through a LUT
        if d in luts:
            put(d, 1, i)
        else:
            free[1].remove(i)
            at[(('through', d), 1)] = f'l1_{i}'
    rest = [b for b in luts if b in need0] + [b for b in luts if b in wide and (b, 1) not in at] + \
           [b for b in luts if b not in need0 and b not in wide and (b, 1) not in at]
    for b in rest:
        col = 0 if b in need0 else 1 if b in wide else (0 if free[0] else 1)
        if not free[col]:
            raise Misfit(f'{len(luts)} LUT4 and their order do not fit {" + ".join(str(n) for n, _ in COLUMNS)}')
        put(b, col, free[col][0])
    for (b, col), l in at.items():
        if b not in luts:                                     # a wire through a LUT
            d = b[1]
            conf[l] = (0, []) if d in ('0', 'x') else (0xFFFF, []) if d == '1' else (0xAAAA, [src(d, col)])
        else:
            tab, pins = luts[b]
            n = len(pins)
            conf[l] = (sum((tab >> (k & (1 << n) - 1) & 1) << k for k in range(16)), [src(x, col) for x in pins])
    outs = {}
    for o in OUTPUTS:
        if o not in mod['ports']:
            raise Misfit(f'no output {o}')
        b = ends[o]
        if b in ('0', 'x', 'z'):
            outs[o] = None
        elif b == '1':
            outs[o] = '1'
        elif bit[b][0] == 'lut':
            outs[o] = 'f' + next(at[(b, c)] for c in range(len(COLUMNS)) if (b, c) in at)[1:]      # (the first column first)
        else:
            outs[o] = src(b, None)
    return conf, outs


def width(sink):
    return len(sources(sink)).bit_length()


def layout():
    """the configuration's fields in the order they are shifted in: (name, bits)"""
    for c, (n, _) in enumerate(COLUMNS):
        for i in range(n):
            yield f'l{c}_{i}', 16
            for p in range(4):
                yield f'l{c}_{i}.{p}', width(f'l{c}_{i}.{p}')
    for o in OUTPUTS:
        yield o, width(o)


def configure(conf, outs):
    v = {}
    for l, (tab, pins) in conf.items():
        v[l] = tab
        for p, s in enumerate(pins):
            v[f'{l}.{p}'] = sources(f'{l}.{p}').index(s) + 1
    for o, s in outs.items():
        v[o] = sources(o).index(s) + 1 if s else 0
    return v


def pack(v):
    """the fields as one number, the first field in the lowest bits, and its length"""
    n = word = 0
    for name, w in layout():
        word |= v.get(name, 0) << n
        n += w
    return word, n


# ── the same through nextpnr and gowin_pack ──
def through_gowin(conf, outs, chip, tools):
    nano = json.load(open(os.path.join(chip, 'nano.json')))
    nets, cells = {'0': '0', '1': '1'}, {}

    def net(n):
        return nets.setdefault(n, len(nets) + 2)
    ports = {'ck': dict(direction='input', bits=[net('pad ck')])}
    cells['ck_ibuf'] = dict(type='IBUF', connections={'I': [net('pad ck')], 'O': [net('ck')]}, parameters={}, attributes={})
    use = {s for _, p in conf.values() for s in p} | set(outs.values())
    for n in INPUTS:
        if n in use:
            ports[n] = dict(direction='input', bits=[net('pad ' + n)])
            cells[n + '_ibuf'] = dict(type='IBUF', connections={'I': [net('pad ' + n)], 'O': [net(n)]}, parameters={}, attributes={})
    for l, (tab, pins) in conf.items():
        cells[l] = dict(type='LUT4', parameters={'INIT': f'{tab:016b}'}, attributes={'BEL': nano['bels'][l], 'keep': '1'},
                        connections={**{f'I{k}': [net(pins[k]) if k < len(pins) else '0'] for k in range(4)}, 'F': [net('f' + l[1:])]})
        q = 'q' + l[1:]
        if q in QS:
            cells[q] = dict(type='DFF', parameters={}, attributes={'BEL': nano['bels'][l].replace('LUT', 'DFF'), 'keep': '1'},
                            connections={'D': [net('f' + l[1:])], 'CLK': [net('ck')], 'Q': [net(q)]})
    for o in OUTPUTS:
        ports[o] = dict(direction='output', bits=[net('pad ' + o)])
        cells[o + '_obuf'] = dict(type='OBUF', connections={'I': [net(outs[o]) if outs[o] else '0'], 'O': [net('pad ' + o)]}, parameters={}, attributes={})
    for c in cells.values():
        c['port_directions'] = {p: 'output' if p in ('O', 'F', 'Q') else 'input' for p in c['connections']}
    mod = dict(attributes={'top': '00000000000000000000000000000001'}, ports=ports, cells=cells,
               netnames={n: dict(bits=[b], attributes={}) for n, b in nets.items() if n not in '01'})
    with tempfile.TemporaryDirectory() as t:
        j, p, fs, rd = (os.path.join(t, n) for n in ('n.json', 'p.json', 'n.fs', 'rd.json'))
        json.dump(dict(creator='trigger', modules={'trigger': mod}), open(j, 'w'))
        env = dict(os.environ, LD_LIBRARY_PATH=f'{tools}/lib', PYTHONPATH=os.path.join(chip, 'py'))

        def run(cmd, what):
            r = subprocess.run(cmd, env=env, capture_output=True, text=True)
            if r.returncode:
                e = [l for l in (r.stdout + r.stderr).splitlines() if 'ERROR' in l or 'Error' in l]
                raise Misfit(f'{what}: {(e or (r.stdout + r.stderr).splitlines()[-3:])}')
        run([f'{tools}/bin/nextpnr-himbaechel', '--chipdb', f'{chip}/chipdb.bin', '--device', 'GW1NZ-LV1QN48C6/I5', '--vopt', f"family={nano['device']}",
             '--vopt', f'cst={chip}/nano.cst', '--json', j, '--write', p], 'nextpnr')
        run([f'{tools}/venv/bin/python', '-c', 'import sys; from apycula.gowin_pack import main; main()', '-d', nano['device'], '-o', fs, p], 'gowin_pack')
        # read back with apicula: the fuses of every tile
        run([f'{tools}/venv/bin/python', '-c', '''
import json, os, sys, apycula
from apycula import chipdb
from apycula.bslib import read_bitstream
n = json.load(open(sys.argv[2]))
db = chipdb.load_chipdb(os.path.join(os.path.dirname(apycula.__file__), n["device"] + ".msgpack.xz"))
t = chipdb.tile_bitmap(db, read_bitstream(sys.argv[1])[0], empty=True)
g = lambda tile, bits: sum(int(t[tuple(tile)][r][c]) << k for k, (r, c) in enumerate(bits))
v = {l["name"]: 0xFFFF ^ g(l["tile"], l["bits"]) for l in n["lut"]}
v.update({m["sink"]: g(m["tile"], m["bits"]) for m in n["mux"]})
json.dump(v, open(sys.argv[3], "w"))''', fs, os.path.join(chip, 'nano.json'), rd], 'the bitstream')
        return json.load(open(rd))


def compare(mine, fs):
    """the fields of a bitstream against the configuration: what is in use must be equal, what is not must be off"""
    used = {l.split('.')[0] for l in mine}
    for name, _ in layout():
        l = name.split('.')[0]
        if l not in used:
            continue                                          # a LUT nobody reads: its fuses mean nothing
        if mine.get(name, 0) != fs[name]:
            raise Misfit(f'the bitstream has {name} = {fs[name]:#x}, the configuration {mine.get(name, 0):#x}')


def compile_trigger(path, yosys=None, gowin=None, tools=None):
    tools = tools or os.environ.get('TOOLS', os.path.expanduser('~/opt/gowin-tools'))
    yosys = yosys or os.environ.get('YOSYS') or (f'{tools}/bin/yosys' if os.path.exists(f'{tools}/bin/yosys') else 'yosys')
    conf, outs = fitted(path, yosys)
    v = configure(conf, outs)
    if gowin:
        compare(v, through_gowin(conf, outs, gowin, tools))
    word, n = pack(v)
    return dict(bits=n, config=f'{word:0{(n + 3) // 4}x}', luts=len(conf), ffs=sum('q' + l[1:] in QS and any('q' + l[1:] in p for _, p in conf.values()) or 'q' + l[1:] in outs.values() for l in conf))


if __name__ == '__main__':
    ap = argparse.ArgumentParser(usage=__doc__)
    ap.add_argument('file'); ap.add_argument('-o'); ap.add_argument('--gowin')
    a = ap.parse_args()
    try:
        c = compile_trigger(a.file, gowin=a.gowin)
    except Misfit as e:
        sys.exit(f'{a.file}: {e}')
    if a.o:
        json.dump(c, open(a.o, 'w'))
    print(f"{os.path.basename(a.file)}: {c['luts']} LUT4, {c['bits']} bits" + (', equal to nextpnr and gowin_pack' if a.gowin else ''))
