#!/bin/sh
# Quartus II (12.1 or later with Cyclone IV): top.sof.  Load it with `quartus_pgm -m JTAG -o "P;top.sof@1"`
set -e
cd "$(dirname "$0")"
for t in map fit asm sta; do ${QUARTUS_ROOTDIR:+$QUARTUS_ROOTDIR/bin/}quartus_$t top > $t.log; done
grep -E 'Total logic elements|Total memory bits' top.fit.summary
