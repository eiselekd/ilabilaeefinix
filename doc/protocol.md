# The readout protocol

How a host talks to the trace units over the UART. `host/trace_host.py` does all of this; this page is for writing another
host, or for reading a line capture. Three layers:

```
host  <--- UART, 8N1 --->  trace_uart  <--- ring, 8 bits --->  unit 0 -> unit 1 -> ... -> back to trace_uart
           1. bytes, framed and checked         2. hop: which unit      3. commands and answers
```

All numbers are little endian. Examples are traffic of `verilog/examples/two_domains_uart.v`, in hex.

## 1. The line: frames and their check

Bytes are 8N1 at `rck / DIV` baud. A frame is sent as SLIP:

- `C0` before and after the frame.
- A CRC-16 behind the frame's bytes: CCITT-FALSE, polynomial 0x1021, start 0xFFFF, **high byte first**. The CRC over frame and
  CRC together is 0.
- Inside, frame and CRC alike, `C0` is sent as `DB DC` and `DB` as `DB DD`.

```python
def crc16(data):
    c = 0xFFFF
    for x in data:
        c ^= x << 8
        for _ in range(8):
            c = (c << 1 ^ 0x1021) & 0xFFFF if c & 0x8000 else c << 1 & 0xFFFF
    return c

def to_line(frame):
    c = crc16(frame)
    b = bytes(frame) + bytes([c >> 8, c & 255])
    return b'\xC0' + b.replace(b'\xDB', b'\xDB\xDD').replace(b'\xC0', b'\xDB\xDC') + b'\xC0'
```

The frame `00 00` is `C0 00 00 1D 0F C0` on the line.

A damaged frame is dropped, by the hardware and by the host, and nobody reports it. So every loss looks the same, as
silence, and the host asks again. There is no flow control towards the FPGA: keep less than 1 KB of commands on the way. Towards
the host nothing is lost for want of time; the units wait for the line.

## 2. The ring: which unit

The first byte of every frame, `hop`, says who it is for or from.

**Commands** (bit 7 is 0): each unit that passes a frame on takes 1 off. The unit that gets 0 keeps the frame. So unit `k`, counted
from the host's output, is addressed with `hop = k`. A command nobody takes comes back to the host, with `hop` lowered by
the number of units.

**Answers** (bit 7 is 1): the sender writes 0x80, each unit behind it adds 1. With N units, unit `k`'s answers arrive with

    hop = 0x80 + (N - 1 - k)

**Finding the units**: send INFO to 0x7F and see what comes back.

```
> 7F 00                                  INFO to unit 127, which is not there
< 7D 00                                  it has passed 0x7F - 0x7D = 2 units: N = 2
```

## 3. Commands and answers

The second byte is the operation. R is the bytes of a row, `(W + 7) / 8`.

| command | bytes after `hop` | |
|---|---|---|
| INFO | `00` | what the unit is, and its state |
| LOAD | `01 settings` | the trigger, see below |
| ARM | `02 post[2]`, compressing unit `02 post[4]` | start; `post` rows are kept after the trigger's |
| FORCE | `03` | stop now, without a trigger |
| DISARM | `04` | stop and drop the capture |
| SEND | `05 first[2]` | HEAD and the data again, from word `first` on |

| answer | bytes after `hop` | |
|---|---|---|
| INFO | `10 version id[4] w[2] lgdepth kind state` | |
| HEAD | `11 flags rows[2] trow[2] time0[4] cyc1[4] time1[4]`, compressing unit then `after[4] used[2] x 8` | a capture has ended |
| DATA | `12 first[2] words ...` | words of the buffer, the oldest first |
| ERROR | `13 code op` | command `op` was refused |

INFO, HEAD, DATA and ERROR are the only answers: LOAD, ARM, FORCE and DISARM are silent when they succeed. Ask INFO to know.

**INFO.** `w` is the row's bits, `lgdepth` the depth's logarithm. `kind` is the trigger (0 value and mask, 1 loaded) plus 16 times the
compression (0 none, 1 changed bytes, 2 and repeated rows). `state`: bit 0 armed by the host, bit 1 the order is on its way
to the traced clock, bit 2 that clock has answered, bit 3 the capture has ended.

```
> 00 00
< 81 10 01 0A 00 00 00 24 00 0A 00 00    unit 0: version 1, id 10, 36 bits, 2^10 rows, plain, idle
> 01 00
< 80 10 01 0B 00 00 00 20 00 0B 21 00    unit 1: id 11, 32 bits, 2^11 words, loaded trigger, compression 2
```

**Errors.** 1 unknown command; 2 LOAD or ARM while armed; 3 FORCE while not armed, or SEND with nothing captured; 4 wrong
length, or `post` not below the depth. A LOAD of the wrong length has already spoilt the settings: load again.

```
> 01 03                                  FORCE to an idle unit
< 80 13 03 03                            error 3, command 03
```

### The trigger's settings (LOAD)

- Plain unit: `value[R] mask[R]`. A row triggers when `(row & mask) == (value & mask)` and the `trig` input is 1. After
  power-up the mask is 0: every row does.
- Loaded trigger: four times `value[R] mask[R]`, then `count[2]`, then 53 bytes of configuration. See `trigger.md`. Until the first LOAD the
  configuration is 0, which keeps no row and never triggers.

## A capture

```
> 00 01 5A 00 00 00 00 FF 00 00 00 00    LOAD: trigger when the low byte is 5A
> 00 02 03 00                            ARM, 3 rows after the trigger
                                         ... the trigger comes; the unit speaks unasked:
< 81 11 00 35 00 31 00 09 A2 03 00 35 00 00 00 0A A6 03 00       HEAD
< 81 12 00 00 29 64 95 42 06 2A 64 A5 42 06 ...                  DATA, rows from 0 on
< 81 12 0C 00 35 64 55 43 06 ...                                 DATA, rows from 12 on
```

HEAD says: not forced, 0x35 = 53 rows, the trigger's is number 0x31 = 49, so three follow it. The first row is
`06 42 95 64 29` as a number, 36 bits: the manifest cuts it into signals, lowest bits first.

A DATA frame carries at most 64 bytes of words, or one word where a word is longer. How many follows from the frame's length.
The last frame is the one that completes HEAD's `rows`.

**Several units** take turns frame by frame, so their HEAD and DATA frames arrive mixed; sort them by `hop`. An answer to
a command can come between two DATA frames as well. After DISARM a frame that was already on its way may still arrive.

**Something is missing** when the line falls silent before all rows are there. Send SEND with the first missing number; HEAD
comes again, then the rest. The data stays in the buffer until DISARM. To capture again: DISARM, LOAD if the trigger changes,
ARM.

**A lost command** shows in INFO's `state`: bit 0 is 1 after ARM, 0 after DISARM. Repeating is safe: a second ARM is refused
with error 2, which means the first had arrived.

### Times

`time0` and `time1` are a counter of `rck` at arming and at the end, in **Gray code**; `cyc1` is the number of the domain's clocks
between them. All wrap at 32 bits.

```python
def from_gray(g):
    for k in (16, 8, 4, 2, 1):
        g ^= g >> k
    return g
```

- The domain's clock period, in `rck` periods: `(from_gray(time1) - from_gray(time0)) / cyc1`.
- The last row belongs to `time1`, when the capture ended by a trigger and `en` was 1 all the time. Each row before it is one
  clock earlier.
- All units count the same `rck`, which puts several domains on one time axis, to within about one `rck` period and a few
  clocks of the domain.

## The compressed buffer

An explanation with examples is in `compression.md`.

With compression a word is not a row. A word has

    R + 1 + max(4, (R + 9) / 8) + 6 bytes        (compression 1: + 3 in place of + 6)

and HEAD's `rows` and DATA's `first` count words. The buffer is 8 blocks of `depth / 8` words, each readable alone.

- HEAD's `trow` is the number, 0 to 7, of the oldest block: the first words sent are that block's, then the next one's, modulo 8.
- `used[b]` says how many words of block `b` are valid. Take those, join their bytes, skip the rest.
- `after` is how many rows were kept after the trigger's: the trigger is row `total - 1 - after`.

Inside a block stand **records**: a row with one byte in front, the number of clocks without a row before it (0 to 255). R1 = R + 1
bytes. A block begins with

    cycle[4] count record[R1]        the clock's number, what was pending when the block before was left, a whole record

and goes on with tokens:

| first byte | token |
|---|---|
| bit 0 is 1 | a new record: a map of `(R1 + 8) / 8` bytes, whose bit 1 + b says that byte b has changed; then the changed bytes |
| bit 0 is 0, bit 1 is 0 | the same record again, n times |
| bit 0 is 0, bit 1 is 1 | n times 256 clocks without a row |
| `02` | `02 d[2] count`: the next n records are those d records back; `count` is a token of the second kind |
| `00` | the block ends here |

n is in bits 2 to 7: 1 to 62, or 63 and then n in 2 bytes. The `count` at a block's start is one of these too, or `00` for
nothing; it belongs to the end of the block before. Each record moves the clock on by its first byte plus 1.

```
< 80 11 00 00 01 00 00 24 2B 06 00 04 00 00 00 22 2B 06 00 03 00 00 00 02 00 00 00 ...
      HEAD: 256 words, oldest block 0, 3 rows after the trigger, block 0 has 2 words in use
< 80 12 00 00  00 00 00 00  00  00 82 01 00 00  05 83  05 84  05 85  00 ...
      cycle 0; nothing pending; record: gap 0, row 00000182
      05 = 101 in binary: a record, byte 1 changed (byte 0 is the gap), to 83; then 84, 85; the end
```

Four rows, 0x182 to 0x185, the trigger's the first. A decoder in 50 lines is `undelta` in `host/trace_host.py`.

## Without the UART

`trace_uart` is only a converter. The ring's two ends are byte streams with `valid`, `ready` and `last`, one frame per `last`,
without SLIP and CRC. Any link that carries frames whole can take its place.
