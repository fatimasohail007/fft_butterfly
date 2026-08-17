`timescale 1ns / 1ps

module fft_datapath (
    input  logic              clk,
    input  logic              rst,
    
    // Control Inputs
    input  logic              ld_reg,
    input  logic              comb_en,
    input  logic              out_en,
    
    // Complex Inputs (Q1.7)
    input  logic signed [7:0] a_re,
    input  logic signed [7:0] a_im,
    input  logic signed [7:0] b_re,
    input  logic signed [7:0] b_im,
    input  logic signed [7:0] w_re,
    input  logic signed [7:0] w_im,
    
    // Complex Outputs (Q1.7)
    output logic signed [7:0] x_top_re,
    output logic signed [7:0] x_top_im,
    output logic signed [7:0] x_bot_re,
    output logic signed [7:0] x_bot_im
);

    // Internal Signals
    logic signed [7:0] a_re_in_reg, a_im_in_reg;
    logic signed [7:0] b_re_in_reg, b_im_in_reg;
    logic signed [7:0] w_re_in_reg, w_im_in_reg;

    logic signed [15:0] m1, m2, m3, m4;
    logic signed [15:0] bw_re_full, bw_im_full;
    logic signed [7:0]  bw_re_sat, bw_im_sat;

    logic signed [7:0] bw_re_reg, bw_im_reg;
    logic signed [7:0] a_re_pipe, a_im_pipe;

    logic signed [8:0] xtop_re_full, xtop_im_full;
    logic signed [8:0] xbot_re_full, xbot_im_full;

    // Truncation and Saturation Functions
   function automatic logic signed [7:0] sat_mult(input logic signed [15:0] val);
    logic signed [15:0] shifted;
    shifted = (val + 16'sd64) >>> 7;
    if (shifted > 16'sd127)       return 8'sd127;
    else if (shifted < -16'sd128) return -8'sd128;
    else                          return shifted[7:0];
    endfunction

    function automatic logic signed [7:0] sat_add(input logic signed [8:0] val);
        if (val > 9'sd127)       return 8'sd127;
        else if (val < -9'sd128) return -8'sd128;
        else                     return val[7:0];
    endfunction

    // 1. Input Registers
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            a_re_in_reg <= 8'd0; a_im_in_reg <= 8'd0;
            b_re_in_reg <= 8'd0; b_im_in_reg <= 8'd0;
            w_re_in_reg <= 8'd0; w_im_in_reg <= 8'd0;
        end else if (ld_reg) begin
            a_re_in_reg <= a_re; a_im_in_reg <= a_im;
            b_re_in_reg <= b_re; b_im_in_reg <= b_im;
            w_re_in_reg <= w_re; w_im_in_reg <= w_im;
        end
    end

    // 2. Complex Multiplier Math
    always_comb begin
        m1 = b_re_in_reg * w_re_in_reg;
        m2 = b_im_in_reg * w_im_in_reg;
        m3 = b_re_in_reg * w_im_in_reg;
        m4 = b_im_in_reg * w_re_in_reg;
        
        bw_re_full = m1 - m2;
        bw_im_full = m3 + m4;
        
        bw_re_sat = sat_mult(bw_re_full);
        bw_im_sat = sat_mult(bw_im_full);
    end

    // 3. Pipeline Registers (with A Delay Line)
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            bw_re_reg <= 8'd0; bw_im_reg <= 8'd0;
            a_re_pipe <= 8'd0; a_im_pipe <= 8'd0;
        end else if (comb_en) begin
            bw_re_reg <= bw_re_sat; 
            bw_im_reg <= bw_im_sat;
            a_re_pipe <= a_re_in_reg; 
            a_im_pipe <= a_im_in_reg;
        end
    end

    // 4. Butterfly Cross-Addition Math
    always_comb begin
        xtop_re_full = a_re_pipe + bw_re_reg;
        xtop_im_full = a_im_pipe + bw_im_reg;
        xbot_re_full = a_re_pipe - bw_re_reg;
        xbot_im_full = a_im_pipe - bw_im_reg;
    end

    // 5. Output Registers
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            x_top_re <= 8'd0; x_top_im <= 8'd0;
            x_bot_re <= 8'd0; x_bot_im <= 8'd0;
        end else if (out_en) begin
            x_top_re <= sat_add(xtop_re_full);
            x_top_im <= sat_add(xtop_im_full);
            x_bot_re <= sat_add(xbot_re_full);
            x_bot_im <= sat_add(xbot_im_full);
        end
    end

endmodule