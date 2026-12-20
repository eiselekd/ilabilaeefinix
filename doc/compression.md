# How the compressed buffer works

`trace_zdomain` takes a row of signals every clock and stores it compressed. This text explains the idea step by step, with
bytes a real unit has written. The exact format, for someone who writes a decoder, is in `protocol.md`, "The compressed buffer".

## The idea

Most signals do not change in most clocks. So the unit stores changes, not values, and what it stores is one serial stream
of bytes in the order of time. There is no fixed place for a clock: some clocks cost nothing, others several bytes.

Every entry of the stream begins with a byte whose lowest bit says what kind it is:

    lowest bit 1    the row has CHANGED: the other bits say which bytes; the new bytes follow
    lowest bit 0    the row has NOT changed: the other bits are a counter; nothing follows

## Clock by clock

A row of 32 bits. The clocks after the first row:

| clock | row | what the unit does | stream |
|---|---|---|---|
| 1 | `12345611`, changed | writes which byte changed, and the byte | `07 00 11` |
| 2 | the same | counter = 1 | |
| 3 | the same | counter = 2 | |
| 4 | the same | counter = 3 | |
| 5 | `12345622`, changed | writes the counter, then the change | `0C` `05 22` |

The counter is written when the pause ends, because only then is its length known.

    05 = 0000 0101    bit 0: a change. bit 1: the gap. bits 2 .. 5: the row's bytes, the lowest first. Here: the lowest byte
    0C = 0000 1100    bit 0 = 0, bit 1 = 0: the same row again. bits 2 .. 7: 3 times

The **gap** is one byte kept in front of each row: the number of clocks without a row before it (`en` low, or the trigger did
not keep the row). It is treated like a byte of the row, so it costs something only when it changes. In the first line it
changed: there had been a pause before the capture's first row, so `07` names the gap and the lowest byte, and `00 11` follow.

A row wider than 6 bytes has more bytes than fit the first entry byte, and the map of changed bytes takes more: 2 bytes for
a row of 8, 3 for 16, 5 for 32. The counter stays one byte up to 62; `FC` and two more bytes hold larger numbers.

## Repeats from further back

Loops, polling and regular transfers repeat a whole stretch of rows. The unit keeps the last 512 rows and a small table that
finds where a row was seen last. Four different rows in a loop, eight rounds, are 32 rows:

    3D 01 00 00 A0    round 1, row A0000001: four bytes changed
    25 02 B0          row B0000002
    25 03 C0          row C0000003
    25 04 D0          row D0000004
    25 01 A0          round 2: A0000001 once more as a change, the search answers a few clocks later
    02 04 00 6C       the next 27 rows are those 4 rows back

`02` begins a repeat, `04 00` is the distance, `6C` a counter like the one above: 27. These 128 bytes of rows became 21.

## Clocks without a row

    2D 00 01 00       row 00000100
    07 02 01          row 00000101, and 2 clocks without a row before it

Only the gap and the lowest byte changed. Longer pauses have a counter of their own: bit 0 = 0, bit 1 = 1, counted in 256
clocks. So a capture with `en` keeps its exact times.

## Reading it back

The host starts with a complete row and goes through the entries:

1. A change: copy the row before, replace the named bytes. That is the next row.
2. A counter: the same row again, n times.
3. A repeat: copy n rows from d rows back.

No clock number is stored with a row. It follows from counting: each row is one clock, plus its gap. The whole example, 40 rows
or 160 bytes, took 44 bytes with the first row. `undelta` in `host/trace_host.py` is this decoder.

## Why there are blocks

While the unit waits for its trigger the memory is a ring: new data overwrites the oldest. A change means nothing without the
row before it, so the memory is divided into 8 blocks and each begins with a complete row and its clock number:

    3A 00 00 00  00  3A 00 56 34 12
    clock 58     |   gap 58, row 12345600
                 nothing left over from the block before

A block is dropped as a whole, and what remains can always be read.

## From bytes to the memory

A clock can give no byte or many. The unit collects them until a word of the block RAM is full and writes the word. The word
is as wide as the most one clock can give, so the unit keeps up with any data, one row every clock. Data that does not compress
fills the buffer sooner; it never costs a row.

## What compresses well, and what does not

| signals | |
|---|---|
| idle or rarely changing | very well: a counter |
| loops, polling, regular transfers | well: repeats |
| a counter or an address that steps every clock | poorly: a change every clock, about 1.4 times for 32 bits and an enable |
| a single bit that toggles | poorly: an entry byte and a data byte for one bit |
| random or encrypted data | not at all: about the depth of the raw buffer, or a little less |

Two things help. Connect `en` when only some clocks matter, for example to `valid && ready`. And put signals that change
together next to each other in `row`, the lowest bits first: what shares a byte is stored once.
