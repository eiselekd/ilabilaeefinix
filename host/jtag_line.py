#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
"""jtag_line.py [CABLE] [DEVICE] [INSTANCE] -- the byte channel of Altera's JTAG UART as stdin and stdout, for a board
whose host line is its USB-Blaster:

  trace_host.py --run 'jtag_line.py' -m MANIFEST info

Uses Quartus' own library, $QUARTUS_ROOTDIR/linux64/libjtag_atlantic.so (12.1 and later)."""
import ctypes, os, select, sys, time

root = os.environ.get('QUARTUS_ROOTDIR')
if not root:
    sys.exit('jtag_line: QUARTUS_ROOTDIR is not set')
ctypes.CDLL(f'{root}/linux64/libjtag_client.so', mode=ctypes.RTLD_GLOBAL)      # what the next one needs
lib = ctypes.CDLL(f'{root}/linux64/libjtag_atlantic.so')


def fn(name, res, *args):
    f = getattr(lib, name)
    f.restype, f.argtypes = res, args
    return f


P, S, I = ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int
opened = fn('_Z17jtagatlantic_openPKciiS0_', P, S, I, I, S)
error = fn('_Z22jtagatlantic_get_errorPPKc', I, ctypes.POINTER(S))
read = fn('_Z17jtagatlantic_readP12JTAGATLANTICPcj', I, P, S, ctypes.c_uint)
write = fn('_Z18jtagatlantic_writeP12JTAGATLANTICPKcj', I, P, S, ctypes.c_uint)
close = fn('_Z18jtagatlantic_closeP12JTAGATLANTIC', None, P)

a = sys.argv[1:] + [None] * 3
h = opened(a[0].encode() if a[0] else None, int(a[1] or -1), int(a[2] or -1), b'trace_host')
if not h:
    other = S()
    sys.exit(f'jtag_line: cannot open the JTAG UART: error {error(ctypes.byref(other))} {(other.value or b"").decode()}')
buf, out, live = ctypes.create_string_buffer(4096), b'', True
try:
    while live or out:
        n = read(h, buf, len(buf))
        if n < 0:
            sys.exit('jtag_line: the link is lost')
        if n:
            os.write(1, buf.raw[:n])
        if live and select.select([0], [], [], 0 if n or out else 0.002)[0]:
            d = os.read(0, 4096)
            live = bool(d)
            out += d
        if out:
            k = write(h, out, len(out))
            if k < 0:
                sys.exit('jtag_line: the link is lost')
            out = out[k:]
except (BrokenPipeError, KeyboardInterrupt):
    pass
finally:
    close(h)
