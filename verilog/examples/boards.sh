#!/bin/sh
# boards.sh BOARD STEP...    BOARD: arty ice bemicro (one_domain), arty2 (two_domains on the Arty),
#   arty3 bemicro3 (bus_trigger: the loadable trigger)
#   build     the bitstream, from the files of this tree
#   load      onto the board (iCEstick: into its flash)
#   capture   three captures, every row checked; the longest is kept as trace.json and trace.vcd
#   sums      SHA256SUMS: what the bitstream was built from, the bitstream, the capture
#   check     the sums, and that trace.json gives the rows of trace.vcd
# HDL=vhdl: the same designs in VHDL, in ../../vhdl (the programs that check them are these here)
# Environment: ARTY_SERIAL (the Digilent's USB serial number), VIVADO, VIVADO_RUN (a command that runs `make` in a directory
# it is given, for a build elsewhere), QUARTUS_ROOTDIR, QUARTUS_WRAP (a command in front of Quartus' tools), OFL
set -e
E=$(cd "$(dirname "$0")" && pwd); R=$(dirname "$(dirname "$E")"); HOST=$R/host; R=$R/${HDL:=verilog}; X=$R/examples; [ $HDL = vhdl ] && V=vhd || V=v; b=$1; shift
case $b in
    arty)    x=one_domain; D=$X/$x/board/arty; bit=top.bit; src="build.tcl top.xdc"; arg="--when t0.counter=0x40 --post t0=500"; chk=50;;
    ice)     x=one_domain; D=$X/$x/board/ice; bit=top.bin; src="build.sh top.pcf"; arg="--when t0.counter=0x40 --post t0=100"; chk=50.25;;
    bemicro) x=one_domain; D=$X/$x/board/bemicro; bit=top.sof; src="build.sh top.qpf top.qsf top.sdc"; arg="--when t0.counter=0x40 --post t0=500"; chk=50;;
    arty2)   x=two_domains; D=$X/$x/board/arty; bit=top.bit; src="build.tcl top.xdc"; arg="--post slow=500 --post fast=900"; chk=;;
    arty3)   x=bus_trigger; D=$X/$x/board/arty; bit=top.bit; src="build.tcl top.xdc"; arg="--post bus=100"; chk=;;
    bemicro3) x=bus_trigger; D=$X/$x/board/bemicro; bit=top.sof; src="build.sh top.qpf top.qsf top.sdc"; arg="--post bus=100"; chk=;;
    *) sed -n '2,12s/^# \{0,1\}//p' "$0"; exit 2;;
esac
fail() { echo "$b: FAILED: $*"; exit 1; }
usb() { for d in /sys/bus/usb/devices/*; do [ "$(cat "$d/$1" 2>/dev/null)" = "$2" ] && { echo "$d"; return; }; done; fail "no USB device with $1 $2"; }
at() { printf '%03d%s%03d' "$(cat "$1/busnum")" "$2" "$(cat "$1/devnum")"; }
W=$(mktemp -d "${TMPDIR:-/tmp}/boards.XXXXXX"); trap 'rm -rf "$W"' EXIT
host() { python3 -I -B "$HOST/trace_host.py" "$@"; }
cd "$D"
rtl=$(cat $src | grep -oE '\btrace_[a-z]+\b' | awk '!s[$0]++')                   # the units, as the build script names them
for step in "$@"; do case $step in
build)
    mkdir -p "$W/b/rtl" "$W/b/x/y/z/w"; B=$W/b/x/y/z/w                      # outside the tree, with the same relative paths
    cp top.$V $src "$B/"; for u in $rtl; do cp "$R/rtl/$u.$V" "$W/b/rtl/"; done
    case $b in
    arty*) cp "$W"/b/rtl/*.$V "$B/"                                         # flat, so that it can be built elsewhere
        printf 'all:\n\tRTL=. %s -mode batch -source build.tcl -nojournal -log vivado.log > out.log 2>&1\n' "${VIVADO:-vivado}" > "$B/Makefile"
        if [ -n "$VIVADO_RUN" ]; then $VIVADO_RUN "$B" > "$W/run.log" 2>&1 || fail "$(tail -2 "$W/run.log")"; else make -C "$B" > /dev/null || fail "$(grep -m1 ERROR "$B/vivado.log")"; fi
        grep -q 'All user specified timing constraints are met' "$B/timing.rpt" || fail "timing not met"
        grep -A6 'Design Timing Summary' "$B/timing.rpt" | tail -1 | awk '{print "worst slack " $1 " ns"}';;
    ice) sh "$B/build.sh" 2>&1 | grep -E 'ICESTORM_LC|Max freq' | tail -1;;
    bemicro*) $QUARTUS_WRAP sh "$B/build.sh"; grep -q '^Slack : -' "$B/top.sta.summary" && fail "timing not met";;
    esac
    [ -s "$B/$bit" ] || fail "no bitstream"; cp "$B/$bit" "$D/"; echo "$b: $bit built";;
load) case $b in
    arty*) d=$(usb serial "${ARTY_SERIAL:?the Arty\'s USB serial number}"); "${OFL:-openFPGALoader}" -c digilent --busdev-num "$(at "$d" :)" top.bit > "$W/log" 2>&1 || fail "$(tail -1 "$W/log")";;
    ice) d=$(usb manufacturer Lattice); iceprog -d "d:$(at "$d" /)" top.bin > "$W/log" 2>&1 && grep -q 'VERIFY OK' "$W/log" || fail "$(tail -1 "$W/log")"; sleep 1;;
    bemicro*) cp top.sof "$W/"; $QUARTUS_WRAP "${QUARTUS_ROOTDIR:+$QUARTUS_ROOTDIR/bin/}quartus_pgm" -m JTAG -o "P;$W/top.sof@1" > "$W/log" 2>&1 || fail "$(grep -m1 Error "$W/log" || tail -1 "$W/log")";;
    esac; echo "$b: loaded";;
capture)
    for k in 1 2 3; do
        [ $x = bus_trigger ] && { chk=$(echo after10 third_late noanswer | cut -d' ' -f$k); trg="--trigger bus=$E/$x/$chk.v"; }      # a trigger each; noanswer is kept
        case $b in
        bemicro*) $QUARTUS_WRAP timeout 100 python3 -I -B "$HOST/trace_host.py" --run "python3 -I -B $HOST/jtag_line.py" -m manifest.json capture $arg $trg --csv "$W/$k.csv" --vcd "$W/$k.vcd" --raw "$W/$k.json" > "$W/out" 2>&1 || fail "$(tail -1 "$W/out")";;
        *) [ $b = ice ] && d=$(usb manufacturer Lattice) || d=$(usb serial "${ARTY_SERIAL:?}")
           timeout 100 python3 -I -B "$HOST/trace_host.py" --serial "/dev/$(ls "$d":1.1 | grep ttyUSB):115200" -m manifest.json capture $arg $trg --csv "$W/$k.csv" --vcd "$W/$k.vcd" --raw "$W/$k.json" > "$W/out" 2>&1 || fail "$(tail -1 "$W/out")";;
        esac
        python3 -I -B "$E/$x/check.py" "$W/$k.csv" $chk || fail "capture $k"
    done; k=$(wc -l "$W"/?.csv | grep -v total | sort -n | tail -1 | sed 's#.*/\(.\)\.csv#\1#'); [ $x = bus_trigger ] && k=3           # the longest
    cp "$W/$k.json" trace.json; cp "$W/$k.vcd" trace.vcd;;
sums) (for u in $rtl; do echo "../../../../rtl/$u.$V"; done; for f in top.$V $src $bit manifest.json trace.json trace.vcd; do echo "$f"; done) | xargs sha256sum > SHA256SUMS; echo "$b: $(wc -l < SHA256SUMS) sums";;
check) sha256sum -c --quiet SHA256SUMS || fail "the files are not those the bitstream was built from"
    host --from trace.json --vcd "$W/r.vcd" > /dev/null && cmp -s "$W/r.vcd" trace.vcd || fail "trace.json and trace.vcd differ"; echo "$b: check ok";;
*) fail "no step $step";;
esac; done
