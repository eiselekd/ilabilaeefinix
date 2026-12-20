// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_jtag.v -- the ring's two ends on the JTAG of an Intel (Altera) FPGA, for a board whose only line to the host is its
// USB-Blaster.  Uses Quartus' cell alt_jtag_atlantic, the byte channel of its JTAG UART.
//
//   trace_jtag u (
//     .rck, .rrst
//     .cmd_valid .cmd_ready .cmd_data[8] .cmd_last      to the first unit's ri_*
//     .rsp_valid .rsp_ready .rsp_data[8] .rsp_last )    from the last unit's ro_*
//
//   The host: trace_host.py --run 'host/jtag_line.py'.  Frames as on the UART: SLIP with a CRC-16.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
// needs trace_frames.v

module trace_jtag (
  input  wire rck,
  input  wire rrst,
  output wire [7:0] cmd_data,
  output wire cmd_last,
  output wire cmd_valid,
  input  wire cmd_ready,
  input  wire [7:0] rsp_data,
  input  wire rsp_last,
  input  wire rsp_valid,
  output wire rsp_ready
);
  reg  r_val;
  reg  [7:0] r_dat;
  wire r_ena;
  wire [7:0] t_dat;
  wire t_ena;
  reg  run;
  wire [7:0] tx_data;
  wire tx_valid, j_t_pause, i_i_ready;
  wire [7:0] i_con_data;
  wire i_con_valid, o_con_ready;
  wire ci_ready = 1;
  wire co_valid = 0;
  wire [7:0] co_data = 0;

  always @(posedge rck) begin
    if (rrst) begin
      run <= 0;
      r_val <= 0;
      r_dat <= 0;
    end else begin
      run <= 1;
      r_val <= r_ena && tx_valid;
      r_dat <= tx_data;
    end
  end

  alt_jtag_atlantic #(.INSTANCE_ID(0), .LOG2_RXFIFO_DEPTH(6), .LOG2_TXFIFO_DEPTH(6), .SLD_AUTO_INSTANCE_INDEX("YES")) j (
    .clk(rck),
    .rst_n(run),
    .r_dat(r_dat),
    .r_val(r_val),
    .r_ena(r_ena),
    .t_dat(t_dat),
    .t_dav(1'd1),
    .t_ena(t_ena),
    .t_pause(j_t_pause)
  );

  wire rx_data_err = 0;

  trace_slip_rx i (
    .clk(rck),
    .rst(rrst),
    .i_data_v(t_dat),
    .i_data_err(rx_data_err),
    .i_valid(t_ena),
    .i_ready(i_i_ready),
    .f_data(cmd_data),
    .f_last(cmd_last),
    .f_valid(cmd_valid),
    .f_ready(cmd_ready),
    .con_data(i_con_data),
    .con_valid(i_con_valid),
    .con_ready(ci_ready),
    .drops()
  );

  trace_slip_tx o (
    .clk(rck),
    .rst(rrst),
    .f_data(rsp_data),
    .f_last(rsp_last),
    .f_valid(rsp_valid),
    .f_ready(rsp_ready),
    .con_data(co_data),
    .con_valid(co_valid),
    .con_ready(o_con_ready),
    .o_data(tx_data),
    .o_valid(tx_valid),
    .o_ready(r_ena)
  );
endmodule

/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
/* verilator lint_on PINCONNECTEMPTY */
