////////////////////////////////////////////////////////////////////////////////
// Module: level trigger of the scope modules that do not use rp_adc_trig:
//         hysteresis at the ends of the ADC scale
// (c) Red Pitaya  (redpitaya.com)
////////////////////////////////////////////////////////////////////////////////
// The cases of rp_adc_trig_tb.sv on the trigger code inside a scope module. The decimated data,
// the level and the hysteresis are forced, the trigger pulses are counted inside the module.
//   DUT=<module>  DW=<ADC width>
//   ONE_LEVEL     channel B uses the level of channel A (pyrpl scope)
//   TRIG_BLOCK    red_pitaya_trigger_block of pyrpl, one channel

`timescale 1ns / 1ps

`ifndef DUT
  `define DUT red_pitaya_scope
`endif
`ifndef DW
  `define DW 14
`endif

module scope_trig_hyst_tb;

localparam integer DW   = `DW;
localparam integer FS   = 1 << (DW-1);
localparam integer HYST = 20;
localparam integer N    = 100;

logic          clk  = 1'b0;
logic          rstn = 1'b0;
logic [DW-1:0] dat = '0, level = '0, hyst = '0;
integer        cnt [0:3];
integer        errors = 0;

always #4 clk = ~clk;

`ifdef TRIG_BLOCK
`DUT dut (.clk_i (clk), .rstn_i (rstn), .addr (16'h0), .wen (1'b0), .ren (1'b0), .wdata (32'h0));
wire [3:0] trig = {dut.adc_trig_an, dut.adc_trig_ap, dut.adc_trig_an, dut.adc_trig_ap};
initial begin
  force dut.dat_i_filtered = dat;
  force dut.set_a_thresh   = level;
  force dut.set_a_hyst     = hyst;
end
`else
`DUT dut (.adc_clk_i (clk), .adc_rstn_i (rstn), .sys_wen (1'b0), .sys_ren (1'b0));
wire [3:0] trig = {dut.adc_trig_bn, dut.adc_trig_bp, dut.adc_trig_an, dut.adc_trig_ap};
initial begin
  force dut.adc_dv      = 1'b1;
  force dut.adc_a_dat   = dat;
  force dut.adc_b_dat   = dat;
  force dut.set_a_tresh = level;
  force dut.set_a_hyst  = hyst;
`ifndef ONE_LEVEL
  force dut.set_b_tresh = level;
  force dut.set_b_hyst  = hyst;
`endif
end
`endif

always @(posedge clk)
  for (integer i = 0; i < 4; i++)
    if (trig[i] !== 1'b0) cnt[i] <= cnt[i] + 1;

// N periods of lo, hi after the settings and the comparators have settled at lo, hi
task automatic run(input integer lvl, input integer lo, input integer hi, input integer exp_p, input integer exp_n);
  @(negedge clk);
  rstn  = 1'b0;
  level = lvl;
  hyst  = HYST;
  repeat (4) @(negedge clk);
  rstn  = 1'b1;
  repeat (2) begin
    dat = lo; repeat (6) @(negedge clk);
    dat = hi; repeat (6) @(negedge clk);
  end
  for (integer i = 0; i < 4; i++) cnt[i] = 0;
  for (integer i = 0; i < N; i++) begin
    dat = lo; repeat (3) @(negedge clk);
    dat = hi; repeat (3) @(negedge clk);
  end
  repeat (4) @(negedge clk);
  for (integer i = 0; i < 4; i++)
    if (cnt[i] != (i % 2 ? exp_n : exp_p)) begin
      errors = errors + 1;
      $display("ERROR channel %s %s: level %0d, input %0d/%0d: %0d triggers, expected %0d",
               i < 2 ? "A" : "B", i % 2 ? "falling" : "rising", lvl, lo, hi, cnt[i], i % 2 ? exp_n : exp_p);
    end
endtask

initial begin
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
  if (errors == 0) $display("SUCCESS");
  else             $display("FAILURE");
  $finish;
end

endmodule
