/**
 * $Id: rp_adc_trig.v 2024-03-15
 *
 * @brief Red Pitaya ADC trigger
 *
 * @Author Jure Trnovec
 *
 * (c) Red Pitaya  http://www.redpitaya.com
 *
 * This part of code is written in Verilog hardware description language (HDL).
 * Please visit http://en.wikipedia.org/wiki/Verilog
 * for more details on the language used herein.
 */


/*
GENERAL DESCRIPTION:
Within this module we create the ADC signal threshold triggers.

A trigger re-arms when the signal passes level + hysteresis (falling edge) or
level - hysteresis (rising edge).  The two limits are computed one bit wider and
kept LIM_LSB codes inside the range of the ADC.  Without this a limit past the
end of a full DW bit range wraps to the opposite sign and the hysteresis is gone,
and a limit past the end of a narrower ADC range is never reached and the trigger
never re-arms.  Two codes are needed: the comparison is strict, and the equalizer
(osc_filter) at unity gain lowers every positive code by one, so a clipped signal
reads max - 1.  A level inside these last codes has no hysteresis.
*/

module rp_adc_trig #(
  parameter DW     = 14, // width of the data, the level and the hysteresis
  parameter ADC_DW = DW  // native ADC width, sign extended to DW
)(
  // ADC
  input                 adc_clk_i       ,  // ADC clock
  input                 adc_rstn_i      ,  // ADC reset - active low

  input      [ DW-1: 0] adc_dat_i       ,
  input                 adc_dv_i        ,
  input      [ DW-1: 0] set_tresh_i     ,
  input      [ DW-1: 0] set_hyst_i      ,
  input                 set_hres_i      ,  // data scaled from ADC_DW to the full DW

  output reg            adc_trig_p_o    ,
  output reg            adc_trig_n_o
);

reg  [  2-1: 0] adc_scht_p  ;
reg  [  2-1: 0] adc_scht_n  ;
reg  [ DW-1: 0] set_treshp ;
reg  [ DW-1: 0] set_treshm ;

localparam integer LIM_LSB  = 2;
localparam integer HRES_SHL = DW - ADC_DW;
localparam signed [DW:0] LIM_MAX      =  (1 <<< (ADC_DW-1)) - 1 - LIM_LSB;
localparam signed [DW:0] LIM_MIN      = -(1 <<< (ADC_DW-1)) + LIM_LSB;
localparam signed [DW:0] LIM_MAX_HRES = LIM_MAX <<< HRES_SHL;
localparam signed [DW:0] LIM_MIN_HRES = LIM_MIN <<< HRES_SHL;

reg  signed [ DW: 0] tresh_sum_p ;
reg  signed [ DW: 0] tresh_sum_m ;
reg  signed [ DW: 0] lim_max     ;
reg  signed [ DW: 0] lim_min     ;

// The settings are static during an acquisition, the extra stage only keeps the
// adders and the comparators in separate clocks.
always @(posedge adc_clk_i) begin
   if (set_hres_i) begin
      lim_max <= LIM_MAX_HRES ;
      lim_min <= LIM_MIN_HRES ;
   end else begin
      lim_max <= LIM_MAX ;
      lim_min <= LIM_MIN ;
   end
   tresh_sum_p <= $signed(set_tresh_i) + $signed(set_hyst_i) ;
   tresh_sum_m <= $signed(set_tresh_i) - $signed(set_hyst_i) ;
end

always @(posedge adc_clk_i)
if (adc_rstn_i == 1'b0) begin
   adc_scht_p   <=  2'h0 ;
   adc_scht_n   <=  2'h0 ;
   adc_trig_p_o <=  1'b0 ;
   adc_trig_n_o <=  1'b0 ;
end else begin
   set_treshp <= (tresh_sum_p > lim_max) ? lim_max[DW-1:0] : tresh_sum_p[DW-1:0] ; // positive
   set_treshm <= (tresh_sum_m < lim_min) ? lim_min[DW-1:0] : tresh_sum_m[DW-1:0] ; // and negative treshold

   if (adc_dv_i) begin
           if ($signed(adc_dat_i) >= $signed(set_tresh_i ))      adc_scht_p[0] <= 1'b1 ;  // treshold reached
      else if ($signed(adc_dat_i) <  $signed(set_treshm  ))      adc_scht_p[0] <= 1'b0 ;  // wait until it goes under hysteresis
           if ($signed(adc_dat_i) <= $signed(set_tresh_i ))      adc_scht_n[0] <= 1'b1 ;  // treshold reached
      else if ($signed(adc_dat_i) >  $signed(set_treshp  ))      adc_scht_n[0] <= 1'b0 ;  // wait until it goes over hysteresis
   end

   adc_scht_p[1] <= adc_scht_p[0] ;
   adc_scht_n[1] <= adc_scht_n[0] ;

   adc_trig_p_o <= adc_scht_p[0] && !adc_scht_p[1] ; // make 1 cyc pulse 
   adc_trig_n_o <= adc_scht_n[0] && !adc_scht_n[1] ;
end

endmodule