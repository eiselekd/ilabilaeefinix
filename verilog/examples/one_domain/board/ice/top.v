// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// top.v -- three signals of one clock on a Lattice iCEstick (iCE40HX1K), traced by the small unit, read over the USB UART.
// 50.25 MHz, the nearest the PLL makes of the 12 MHz crystal.
//
//   enable   1 for one clock in 16
//   counter  goes up in the clock after an enable
//   signal0  toggles every 4 counts

module one_domain_ice (
  input  wire clk12,
  input  wire uart_rx,
  output wire uart_tx,
  output wire [4:0] leds
);
  wire lock, clk50;
  wire [3:0] l;
  reg  [5:0] por;
  reg  reset = 1'd1;

  SB_PLL40_CORE #(.FEEDBACK_PATH("SIMPLE"), .DIVR(4'b0000), .DIVF(7'b1000010), .DIVQ(3'b100), .FILTER_RANGE(3'b001)) p (
    .REFERENCECLK(clk12),
    .PLLOUTGLOBAL(clk50),
    .LOCK(lock),
    .BYPASS(1'd0),
    .RESETB(1'd1)
  );

  wire nr = !lock;

  always @(posedge clk50) begin
    if (nr) por <= 0;
    else if (!por[5]) por <= por + 1'b1;
  end

  always @(posedge clk50) begin
    if (nr) reset <= 1;
    else reset <= !por[5];
  end

  one_domain_uart i (
    .c(clk50),
    .r(reset),
    .uart_rx(uart_rx),
    .uart_tx(uart_tx),
    .led(l)
  );

  assign leds = {1'd0, l};
endmodule

module one_domain_uart (
  input  wire c,
  input  wire r,
  input  wire uart_rx,
  output wire uart_tx,
  output wire [3:0] led
);
  wire [7:0] cmd_data;
  wire cmd_last, cmd_valid, cmd_ready;
  wire [7:0] rsp_data;
  wire rsp_last, rsp_valid, rsp_ready;

  trace_uart #(.DIV(436)) h (
    .rck(c),
    .rrst(r),
    .rxd(uart_rx),
    .txd(uart_tx),
    .cmd_data(cmd_data),
    .cmd_last(cmd_last),
    .cmd_valid(cmd_valid),
    .cmd_ready(cmd_ready),
    .rsp_data(rsp_data),
    .rsp_last(rsp_last),
    .rsp_valid(rsp_valid),
    .rsp_ready(rsp_ready)
  );

  one_domain d (
    .c(c),
    .r(r),
    .cmd_data(cmd_data),
    .cmd_last(cmd_last),
    .cmd_valid(cmd_valid),
    .cmd_ready(cmd_ready),
    .rsp_data(rsp_data),
    .rsp_last(rsp_last),
    .rsp_valid(rsp_valid),
    .rsp_ready(rsp_ready),
    .led(led)
  );
endmodule

module one_domain (
  input  wire c,
  input  wire r,
  input  wire [7:0] cmd_data,
  input  wire cmd_last,
  input  wire cmd_valid,
  output wire cmd_ready,
  output wire [7:0] rsp_data,
  output wire rsp_last,
  output wire rsp_valid,
  input  wire rsp_ready,
  output wire [3:0] led
);
  reg  [3:0] div;
  reg  enable;
  reg  [7:0] counter;
  reg  signal0;

  always @(posedge c) begin
    if (r) begin
      div <= 0;
      enable <= 0;
    end else begin
      div <= div + 1'b1;
      enable <= div == 0;
    end
  end

  always @(posedge c) begin
    if (r) begin
      counter <= 0;
      signal0 <= 0;
    end else if (enable) begin
      counter <= counter + 1'b1;
      if (counter[1:0] == 3) signal0 <= !signal0;
    end
  end

  assign led = counter[7:4];

  trace_small #(.W(10), .DEPTH(256), .ID(32'h9b568d72)) u (
    .rck(c),
    .rrst(r),
    .row({signal0, counter, enable}),
    .en(1'd1),
    .trig(1'd1),
    .ri_data(cmd_data),
    .ri_last(cmd_last),
    .ri_valid(cmd_valid),
    .ri_ready(cmd_ready),
    .ro_data(rsp_data),
    .ro_last(rsp_last),
    .ro_valid(rsp_valid),
    .ro_ready(rsp_ready)
  );
endmodule
