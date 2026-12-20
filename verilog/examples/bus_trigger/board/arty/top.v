// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// top.v -- a bus with a rare fault on an Arty A7-100T, 50 MHz, read over the USB UART, for the loadable trigger.
//
//   addr, valid   a master reads the addresses 0x00 .. 0x1f in turn; a request stands until it is answered
//   ready, data   the slave answers 3 clocks after the request
//   faults        how often the status register at 0x10 was late: about every 1.3 seconds its answer takes 14 clocks
//
// The triggers are in the directory above the boards: after10.v, noanswer.v, third_late.v.

module bus_trigger_arty (
  input  wire clk100,
  input  wire uart_rx,
  output wire uart_tx,
  output wire [3:0] leds
);
  wire fb, c0, lock, clk50;
  reg  [5:0] por;
  reg  reset = 1'd1;

  MMCME2_BASE #(.CLKIN1_PERIOD(10.0), .CLKFBOUT_MULT_F(10.0), .CLKOUT0_DIVIDE_F(20.0)) m (
    .CLKIN1(clk100),
    .CLKFBIN(fb),
    .CLKFBOUT(fb),
    .CLKOUT0(c0),
    .LOCKED(lock),
    .PWRDWN(1'd0),
    .RST(1'd0)
  );

  BUFG b (
    .I(c0),
    .O(clk50)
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

  bus_trigger_uart i (
    .c(clk50),
    .r(reset),
    .uart_rx(uart_rx),
    .uart_tx(uart_tx),
    .led(leds)
  );
endmodule

module bus_trigger_uart (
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

  trace_uart #(.DIV(434)) h (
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

  bus_trigger d (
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

module bus_trigger (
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
  output reg  [3:0] led
);
  reg  [7:0] addr;
  reg  valid, ready;
  reg  [7:0] data;
  // clocks until the answer, or until the next request
  reg  [3:0] pause;
  // the next answer of 0x10 is a late one
  reg  [25:0] age;
  reg  late;

  always @(posedge c) begin
    if (r) age <= 0;
    else age <= age + 1'b1;
  end

  always @(posedge c) begin
    if (r) begin
      late <= 0;
      ready <= 0;
      pause <= 0;
      valid <= 0;
      led <= 0;
      addr <= 0;
      data <= 0;
    end else begin
      if (age == 0) late <= 1;
      ready <= 0;
      if (pause != 0) pause <= pause - 1'b1;
      // a new request
      if (!valid) begin
        if (pause == 0) begin
          valid <= 1;
          if (late && addr == 8'h10) begin
            pause <= 13;
            late <= 0;
            led <= led + 1'b1;
          end else pause <= 2;
        end
      end else if (ready) begin
        // answered
        valid <= 0;
        addr <= {3'd0, addr[4:0] + 1'b1};
        pause <= 1;
      end else if (pause == 0) begin
        ready <= 1;
        data <= addr ^ 8'ha5;
      end
    end
  end

  trace_zdomain #(.W(22), .DEPTH(1024), .ID(32'h2b1cf434)) u (
    .ck(c),
    .row({led, data, addr, ready, valid}),
    .en(1'd1),
    .trig(1'd1),
    .rck(c),
    .rrst(r),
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
