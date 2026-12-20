// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// top.v -- three signals of one 50 MHz clock on an Arrow BeMicro SDK (EP4CE22), traced by a compressing unit, read over the
// USB-Blaster: the board has no UART.
//
//   enable   1 for one clock in 16
//   counter  goes up in the clock after an enable
//   signal0  toggles every 4 counts

module one_domain_bemicro (
  input  wire clk50,
  output wire [7:0] leds
);
  wire [3:0] l;
  reg  [5:0] por;
  reg  reset = 1'd1;

  always @(posedge clk50) if (!por[5]) por <= por + 1'b1;

  always @(posedge clk50) reset <= !por[5];

  one_domain_jtag i (
    .c(clk50),
    .r(reset),
    .led(l)
  );

  assign leds = ~{4'd0, l};   // an LED lights at 0
endmodule

module one_domain_jtag (
  input  wire c,
  input  wire r,
  output wire [3:0] led
);
  wire [7:0] cmd_data;
  wire cmd_last, cmd_valid, cmd_ready;
  wire [7:0] rsp_data;
  wire rsp_last, rsp_valid, rsp_ready;

  trace_jtag h (
    .rck(c),
    .rrst(r),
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
  reg  [24:0] slow;

  always @(posedge c) begin
    if (r) begin
      div <= 0;
      enable <= 0;
      slow <= 0;
    end else begin
      div <= div + 1'b1;
      enable <= div == 0;
      slow <= slow + 1'b1;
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

  assign led = slow[24:21];

  trace_zdomain #(.W(10), .DEPTH(1024), .ID(32'h9b568d72)) u (
    .ck(c),
    .row({signal0, counter, enable}),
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
