`timescale 1ns / 1ps

module fft_butterfly_top (
    input  logic              clk,
    input  logic              rst,
    input  logic              start,
    
    // Complex Input A (Q1.7)
    input  logic signed [7:0] a_re,
    input  logic signed [7:0] a_im,
    
    // Complex Input B (Q1.7)
    input  logic signed [7:0] b_re,
    input  logic signed [7:0] b_im,
    
    // Complex Twiddle Factor W (Q1.7)
    input  logic signed [7:0] w_re,
    input  logic signed [7:0] w_im,
    
    // Complex Output X_top (Q1.7)
    output logic signed [7:0] x_top_re,
    output logic signed [7:0] x_top_im,
    
    // Complex Output X_bottom (Q1.7)
    output logic signed [7:0] x_bot_re,
    output logic signed [7:0] x_bot_im,
    
    // Control Outputs
    output logic              busy,
    output logic              done
);

    // Internal interconnecting wires
    logic w_ld_reg;
    logic w_comb_en;
    logic w_out_en;

    // Instantiate Controller
    fft_controller u_controller (
        .clk     (clk),
        .rst     (rst),
        .start   (start),
        .ld_reg  (w_ld_reg),
        .comb_en (w_comb_en),
        .out_en  (w_out_en),
        .busy    (busy),
        .done    (done)
    );

    // Instantiate Datapath
    fft_datapath u_datapath (
        .clk      (clk),
        .rst      (rst),
        .ld_reg   (w_ld_reg),
        .comb_en  (w_comb_en),
        .out_en   (w_out_en),
        .a_re     (a_re),
        .a_im     (a_im),
        .b_re     (b_re),
        .b_im     (b_im),
        .w_re     (w_re),
        .w_im     (w_im),
        .x_top_re (x_top_re),
        .x_top_im (x_top_im),
        .x_bot_re (x_bot_re),
        .x_bot_im (x_bot_im)
    );

endmodule