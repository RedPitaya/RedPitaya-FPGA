////////////////////////////////////////////////////////////////////////////////
// Module: ADC level trigger testbench: hysteresis at the ends of the ADC scale
// (c) Red Pitaya  (redpitaya.com)
////////////////////////////////////////////////////////////////////////////////
// For every data width of the boards (14, 12 and 16 bit ADC, the narrower ones also in
// the 16 bit mode) counts the triggers of both edges with the level at 0, at the last
// place where level +- hysteresis is inside the scale, past it and close to its end:
//   - a signal toggling around the level by less than the hysteresis gives at most the one
//     trigger of the start;
//   - a signal over the full scale triggers every period, also when it reads max - 1 at the
//     top (the equalizer at unity gain).

`timescale 1ns / 1ps

module rp_adc_trig_check #(
  parameter integer DW     = 16,
  parameter integer ADC_DW = 16,
  parameter integer HRES   = 0
)(
  input  logic   clk,
  input  logic   start,
  output logic   done,
  output integer errors
);

localparam integer FS   = 1 << (ADC_DW-1);
localparam integer K    = HRES ? 1 << (DW-ADC_DW) : 1;
localparam integer HYST = 20;
localparam integer N    = 100;

logic          rstn = 1'b0;
logic          hres = HRES != 0;
logic [DW-1:0] dat = '0, level = '0, hyst = '0;
wire           trig_p, trig_n;
integer        cnt_p = 0, cnt_n = 0;

rp_adc_trig #(.DW (DW), .ADC_DW (ADC_DW)) dut (
  .adc_clk_i    (clk),
  .adc_rstn_i   (rstn),
  .adc_dat_i    (dat),
  .adc_dv_i     (1'b1),
  .set_tresh_i  (level),
  .set_hyst_i   (hyst),
  .set_hres_i   (hres),
  .adc_trig_p_o (trig_p),
  .adc_trig_n_o (trig_n)
);

always @(posedge clk) begin
  if (trig_p) cnt_p <= cnt_p + 1;
  if (trig_n) cnt_n <= cnt_n + 1;
end

// N periods of lo, hi after the settings and the comparator have settled at lo, hi
task automatic run(input integer lvl, input integer lo, input integer hi, input integer exp_p, input integer exp_n);
  @(negedge clk);
  rstn  = 1'b0;
  level = lvl * K;
  hyst  = HYST * K;
  repeat (4) @(negedge clk);
  rstn  = 1'b1;
  repeat (2) begin
    dat = lo * K; repeat (6) @(negedge clk);
    dat = hi * K; repeat (6) @(negedge clk);
  end
  cnt_p = 0;
  cnt_n = 0;
  for (integer i = 0; i < N; i++) begin
    dat = lo * K; repeat (3) @(negedge clk);
    dat = hi * K; repeat (3) @(negedge clk);
  end
  repeat (4) @(negedge clk);
  if (cnt_p != exp_p || cnt_n != exp_n) begin
    errors = errors + 1;
    $display("ERROR %0d bit ADC in %0d bit%s: level %0d, input %0d/%0d: rising %0d (expected %0d), falling %0d (expected %0d)",
             ADC_DW, DW, HRES ? ", 16 bit mode" : "", lvl, lo, hi, cnt_p, exp_p, cnt_n, exp_n);
  end
endtask

initial begin
  errors = 0;
  done   = 1'b0;
  wait (start);
  for (integer s = -1; s <= 1; s += 2) begin
    // around the level: 0, the limit at the clamp and past it, close to the end
    run(0,             -5,                  5,                   0, 0);
    run(s*(FS-23),     s*(FS-23) - 5,       s*(FS-23) + 5,       0, 0);
    run(s*(FS-20),     s*(FS-20) - 5,       s*(FS-20) + 5,       0, 0);
    run(s*(FS-12),     s*(FS-12) - 5,       s*(FS-12) + 5,       0, 0);
    // full scale, up to max and up to max - 1
    run(s*(FS-23),     -FS,                 FS-1,                N, N);
    run(s*(FS-20),     -FS,                 FS-1,                N, N);
    run(s*(FS-12),     -FS,                 FS-1,                N, N);
    run(s*(FS-12),     -FS,                 FS-2,                N, N);
    // the hysteresis inside the scale is exact: re-arms one code past the limit, not on it
    run(s*100,         s > 0 ? 0 : -121,    s > 0 ? 121 : 0,     N, N);
    run(s*100,         s > 0 ? 0 : -120,    s > 0 ? 120 : 0,     s > 0 ? N : 0, s > 0 ? 0 : N);
  end
  $display("%0d bit ADC in %0d bit%s: %0d errors", ADC_DW, DW, HRES ? ", 16 bit mode" : "", errors);
  done = 1'b1;
end

endmodule

module rp_adc_trig_tb;

logic clk = 1'b0;
always #4 clk = ~clk;

wire    [5:0] done;
wire integer  e0, e1, e2, e3, e4, e5;

rp_adc_trig_check #(.DW (14), .ADC_DW (14), .HRES (0)) c0 (.clk (clk), .start (1'b1),    .done (done[0]), .errors (e0));
rp_adc_trig_check #(.DW (16), .ADC_DW (16), .HRES (0)) c1 (.clk (clk), .start (done[0]), .done (done[1]), .errors (e1));
rp_adc_trig_check #(.DW (16), .ADC_DW (14), .HRES (0)) c2 (.clk (clk), .start (done[1]), .done (done[2]), .errors (e2));
rp_adc_trig_check #(.DW (16), .ADC_DW (14), .HRES (1)) c3 (.clk (clk), .start (done[2]), .done (done[3]), .errors (e3));
rp_adc_trig_check #(.DW (16), .ADC_DW (12), .HRES (0)) c4 (.clk (clk), .start (done[3]), .done (done[4]), .errors (e4));
rp_adc_trig_check #(.DW (16), .ADC_DW (12), .HRES (1)) c5 (.clk (clk), .start (done[4]), .done (done[5]), .errors (e5));

initial begin
  wait (done[5] === 1'b1);
  #1;
  if (e0 + e1 + e2 + e3 + e4 + e5 == 0) $display("SUCCESS");
  else                                  $display("FAILURE");
  $finish;
end

endmodule
