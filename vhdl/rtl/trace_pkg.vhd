-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_pkg.vhd -- the types and functions of the trace units.  `stream_frame_8_t` is the ring: a byte, whether it is the last of
-- its frame, and whether it is there; its ready goes the other way beside it.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package trace_pkg is
  type stream_frame_8_t is record
    data : unsigned(7 downto 0);
    last : std_logic;
    valid : std_logic;
  end record;
  constant STREAM_FRAME_8_ZERO : stream_frame_8_t := (data => (others => '0'), last => '0', valid => '0');

  type uart_rx_t is record
    v : unsigned(7 downto 0);
    err : std_logic;
  end record;
  constant UART_RX_ZERO : uart_rx_t := (v => (others => '0'), err => '0');

  type stream_uart_rx_t is record
    data : uart_rx_t;
    valid : std_logic;
  end record;
  constant STREAM_UART_RX_ZERO : stream_uart_rx_t := (data => UART_RX_ZERO, valid => '0');

  type stream_8_t is record
    data : unsigned(7 downto 0);
    valid : std_logic;
  end record;
  constant STREAM_8_ZERO : stream_8_t := (data => (others => '0'), valid => '0');

  function to_sl(b : boolean) return std_logic;                           -- a condition as a bit
  function to_u(b : std_logic; n : positive := 1) return unsigned;        -- a bit as a number of n bits
  function sel(c : boolean; a, b : unsigned) return unsigned;             -- a when c, else b
  function sel(c : boolean; a, b : std_logic) return std_logic;
  function rep(b : std_logic; n : positive) return unsigned;              -- n times b
  function rep(b : unsigned; n : positive) return unsigned;

  -- the numbers of the generics
  function clog2(n : natural) return natural;                             -- the bits that count n things
  function larger(a, b : integer) return integer;
  function smaller(a, b : integer) return integer;
  function pick(c : boolean; a, b : integer) return integer;
  function to_unsigned(v : unsigned; n : natural) return unsigned;
end package;

package body trace_pkg is
  function to_sl(b : boolean) return std_logic is
  begin
    if b then return '1'; else return '0'; end if;
  end function;
  function to_u(b : std_logic; n : positive := 1) return unsigned is
    variable r : unsigned(n - 1 downto 0) := (others => '0');
  begin
    r(0) := b;
    return r;
  end function;
  function sel(c : boolean; a, b : unsigned) return unsigned is
  begin
    if c then return a; else return b; end if;
  end function;
  function sel(c : boolean; a, b : std_logic) return std_logic is
  begin
    if c then return a; else return b; end if;
  end function;
  function rep(b : std_logic; n : positive) return unsigned is
    variable r : unsigned(n - 1 downto 0);
  begin
    r := (others => b);
    return r;
  end function;
  function rep(b : unsigned; n : positive) return unsigned is
    variable r : unsigned(n * b'length - 1 downto 0);
  begin
    for i in 0 to n - 1 loop
      r((i + 1) * b'length - 1 downto i * b'length) := b;
    end loop;
    return r;
  end function;
  function clog2(n : natural) return natural is
    variable k, p : natural := 0;
  begin
    p := n;
    if p > 0 then p := p - 1; end if;
    while p > 0 loop
      p := p / 2;
      k := k + 1;
    end loop;
    return k;
  end function;
  function larger(a, b : integer) return integer is
  begin
    if a > b then return a; else return b; end if;
  end function;
  function smaller(a, b : integer) return integer is
  begin
    if a < b then return a; else return b; end if;
  end function;
  function pick(c : boolean; a, b : integer) return integer is
  begin
    if c then return a; else return b; end if;
  end function;
  function to_unsigned(v : unsigned; n : natural) return unsigned is
  begin
    return resize(v, n);
  end function;
end package body;

