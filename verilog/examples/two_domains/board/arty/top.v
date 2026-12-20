// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// top.v -- two clock domains on an Arty A7-100T, read at 70 MHz over the USB UART.
//
//   slow   30 MHz   a counter of 12 bits, and `wrap` for the clock it starts again; a plain unit
//   fast   50 MHz   a counter of 8 bits that counts only while `run` is 1, 24 clocks of 32; a compressing unit
//
// About once a second an event in the slow clock (`tick`) is sent to the fast one as a toggle (`tgl`) and triggers both units,
// so the two captures show the same moment.  See doc/clock_domains.md.

module two_domains_arty (
  input  wire clk100,
  input  wire uart_rx,
  output wire uart_tx
);
  wire fb, c0, c1, c2, lock, clk30, clk50, clk70;
  reg  [5:0] pa, pb, pc;
  reg  ra = 1'd1, rb = 1'd1, rc = 1'd1;

  MMCME2_BASE #(.CLKIN1_PERIOD(10.0), .CLKFBOUT_MULT_F(10.5), .CLKOUT0_DIVIDE_F(35.0), .CLKOUT1_DIVIDE(21), .CLKOUT2_DIVIDE(15)) m (
    .CLKIN1(clk100),
    .CLKFBIN(fb),
    .CLKFBOUT(fb),
    .CLKOUT0(c0),
    .CLKOUT1(c1),
    .CLKOUT2(c2),
    .LOCKED(lock),
    .PWRDWN(1'd0),
    .RST(1'd0)
  );

  BUFG b0 (
    .I(c0),
    .O(clk30)
  );

  BUFG b1 (
    .I(c1),
    .O(clk50)
  );

  BUFG b2 (
    .I(c2),
    .O(clk70)
  );

  wire nr = !lock;

  always @(posedge clk30) begin
    if (nr) pa <= 0;
    else if (!pa[5]) pa <= pa + 1'b1;
  end

  always @(posedge clk30) begin
    if (nr) ra <= 1;
    else ra <= !pa[5];
  end

  always @(posedge clk50) begin
    if (nr) pb <= 0;
    else if (!pb[5]) pb <= pb + 1'b1;
  end

  always @(posedge clk50) begin
    if (nr) rb <= 1;
    else rb <= !pb[5];
  end

  always @(posedge clk70) begin
    if (nr) pc <= 0;
    else if (!pc[5]) pc <= pc + 1'b1;
  end

  always @(posedge clk70) begin
    if (nr) rc <= 1;
    else rc <= !pc[5];
  end

  two_domains i (
    .ca(clk30),
    .ra(ra),
    .cb(clk50),
    .rb(rb),
    .rck(clk70),
    .rrst(rc),
    .uart_rx(uart_rx),
    .uart_tx(uart_tx)
  );
endmodule

module two_domains (
  input  wire ca,
  input  wire ra,
  input  wire cb,
  input  wire rb,
  input  wire rck,
  input  wire rrst,
  input  wire uart_rx,
  output wire uart_tx
);
  reg  [11:0] na;
  reg  wrap;
  reg  [7:0] nb;
  reg  [4:0] ph;
  reg  run;
  reg  [24:0] ev;
  reg  tick, tgl, tb1, tickb;
  wire [7:0] cmd_data;
  wire cmd_last, cmd_valid, cmd_ready, rsp_ready;
  reg  tb0_sync0, tb0;
  wire [7:0] o_data;
  wire o_last, o_valid, o_ready;
  wire [7:0] rsp_data;
  wire rsp_last, rsp_valid;

  always @(posedge ca) begin
    if (ra) begin
      na <= 0;
      wrap <= 0;
      ev <= 0;
      tick <= 0;
    end else begin
      na <= na + 1'b1;
      wrap <= na == 12'hfff;
      ev <= ev + 1'b1;
      tick <= ev == 0;
    end
  end

  always @(posedge ca) begin
    if (ra) tgl <= 0;
    else if (tick) tgl <= !tgl;
  end

  always @(posedge cb) begin
    if (rb) begin
      ph <= 0;
      run <= 0;
      tb0_sync0 <= 0;
      tb0 <= 0;
      tb1 <= 0;
      tickb <= 0;
    end else begin
      ph <= ph + 1'b1;
      run <= ph < 24;
      tb0_sync0 <= tgl;
      tb0 <= tb0_sync0;
      tb1 <= tb0;
      tickb <= tb0 ^ tb1;
    end
  end

  always @(posedge cb) begin
    if (rb) nb <= 0;
    else if (run) nb <= nb + 1'b1;
  end

  trace_uart #(.DIV(608)) h (
    .rck(rck),
    .rrst(rrst),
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

  trace_domain #(.W(13), .DEPTH(1024), .ID(32'h7c90bac9)) u (
    .ck(ca),
    .row({wrap, na}),
    .en(1'd1),
    .trig(tick),
    .rck(rck),
    .rrst(rrst),
    .ri_data(cmd_data),
    .ri_last(cmd_last),
    .ri_valid(cmd_valid),
    .ri_ready(cmd_ready),
    .ro_data(o_data),
    .ro_last(o_last),
    .ro_valid(o_valid),
    .ro_ready(o_ready)
  );

  trace_zdomain #(.W(9), .DEPTH(1024), .ID(32'h0901ea52)) u2 (
    .ck(cb),
    .row({nb, run}),
    .en(1'd1),
    .trig(tickb),
    .rck(rck),
    .rrst(rrst),
    .ri_data(o_data),
    .ri_last(o_last),
    .ri_valid(o_valid),
    .ri_ready(o_ready),
    .ro_data(rsp_data),
    .ro_last(rsp_last),
    .ro_valid(rsp_valid),
    .ro_ready(rsp_ready)
  );
endmodule
