`timescale 1ns / 1ps

module fft_butterfly_scoreboard_tb;

    logic clk, rst, start;
    logic signed [7:0] a_re, a_im, b_re, b_im, w_re, w_im;
    logic signed [7:0] x_top_re, x_top_im, x_bot_re, x_bot_im;
    logic busy, done;

    int total_tests = 0;
    int passed_tests = 0;
    int failed_tests = 0;

    fft_butterfly_top uut (
        .clk(clk), .rst(rst), .start(start),
        .a_re(a_re), .a_im(a_im), .b_re(b_re), .b_im(b_im), .w_re(w_re), .w_im(w_im),
        .x_top_re(x_top_re), .x_top_im(x_top_im), .x_bot_re(x_bot_re), .x_bot_im(x_bot_im),
        .busy(busy), .done(done)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Exact Hardware Match Functions
    function automatic logic signed [7:0] golden_sat_mult(input logic signed [15:0] val);
        logic signed [15:0] shifted;
        shifted = (val + 16'sd64) >>> 7;
        if (shifted > 16'sd127)       return 8'sd127;
        else if (shifted < -16'sd128) return -8'sd128;
        else                          return shifted[7:0];
    endfunction

    function automatic logic signed [7:0] golden_sat_add(input logic signed [8:0] val);
        if (val > 9'sd127)       return 8'sd127;
        else if (val < -9'sd128) return -8'sd128;
        else                     return val[7:0];
    endfunction

    task apply_and_check(
        input logic signed [7:0] ta_re, input logic signed [7:0] ta_im,
        input logic signed [7:0] tb_re, input logic signed [7:0] tb_im,
        input logic signed [7:0] tw_re, input logic signed [7:0] tw_im,
        input string test_name
    );
        logic signed [15:0] gm_m1, gm_m2, gm_m3, gm_m4;
        logic signed [15:0] gm_bw_re_full, gm_bw_im_full;
        logic signed [7:0]  gm_bw_re_sat, gm_bw_im_sat;
        logic signed [8:0]  gm_xtop_re_full, gm_xtop_im_full, gm_xbot_re_full, gm_xbot_im_full;
        logic signed [7:0]  exp_xtop_re, exp_xtop_im, exp_xbot_re, exp_xbot_im;
        bit test_pass;

        begin
            total_tests++;
            a_re = ta_re; a_im = ta_im; b_re = tb_re; b_im = tb_im; w_re = tw_re; w_im = tw_im;
            
            start = 1; @(posedge clk); start = 0;
            wait(done == 1'b1); @(posedge clk); 
            
            // Bit-Accurate Integer Math
            gm_m1 = tb_re * tw_re; gm_m2 = tb_im * tw_im;
            gm_m3 = tb_re * tw_im; gm_m4 = tb_im * tw_re;
            
            gm_bw_re_full = gm_m1 - gm_m2; gm_bw_im_full = gm_m3 + gm_m4;
            gm_bw_re_sat = golden_sat_mult(gm_bw_re_full); gm_bw_im_sat = golden_sat_mult(gm_bw_im_full);
            
            gm_xtop_re_full = ta_re + gm_bw_re_sat; gm_xtop_im_full = ta_im + gm_bw_im_sat;
            gm_xbot_re_full = ta_re - gm_bw_re_sat; gm_xbot_im_full = ta_im - gm_bw_im_sat;
            
            exp_xtop_re = golden_sat_add(gm_xtop_re_full); exp_xtop_im = golden_sat_add(gm_xtop_im_full);
            exp_xbot_re = golden_sat_add(gm_xbot_re_full); exp_xbot_im = golden_sat_add(gm_xbot_im_full);
            
            test_pass = (x_top_re == exp_xtop_re) & (x_top_im == exp_xtop_im) & 
                        (x_bot_re == exp_xbot_re) & (x_bot_im == exp_xbot_im);
            
            if (test_pass) begin
                passed_tests++;
            end else begin
                $display("[FAIL] %s", test_name);
                failed_tests++;
            end
        end
    endtask

    initial begin
        start = 0; a_re = 0; a_im = 0; b_re = 0; b_im = 0; w_re = 0; w_im = 0;
        rst = 1; #20; rst = 0; #20;

        apply_and_check(8'd64, 8'd32, 8'd32, 8'd16, 8'd127, 8'd0, "W = 1 + j0");
        apply_and_check(8'd64, 8'd32, 8'd32, 8'd16, 8'd0, -8'sd128, "W = 0 - j1");
        apply_and_check(8'd0, 8'd0, 8'd0, 8'd0, 8'd127, 8'd0, "Zero Input");
        apply_and_check(8'd100, 8'd100, 8'd100, 8'd100, 8'd127, 8'd0, "Pos Sat");
        apply_and_check(-8'sd100, -8'sd100, -8'sd100, -8'sd100, 8'd127, 8'd0, "Neg Sat");
        apply_and_check(8'd0, 8'd0, -8'sd128, -8'sd128, -8'sd128, 8'd127, "Mult_Saturate_Re");
        for (int i = 0; i < 100; i++) begin
            logic signed [7:0] r_a_re, r_a_im, r_b_re, r_b_im, r_w_re, r_w_im;
            string test_label;
            
            // CONSTRAINED RANDOM: Limits inputs to +/- 64
            r_a_re = $urandom_range(0, 255) - 128; 
            r_a_im = $urandom_range(0, 255) - 128;
            r_b_re = $urandom_range(0, 255) - 128; 
            r_b_im = $urandom_range(0, 255) - 128;
            r_w_re = $urandom_range(0, 255) - 128; 
            r_w_im = $urandom_range(0, 255) - 128;
            
            $sformat(test_label, "Random_Iter_%0d", i);
            apply_and_check(r_a_re, r_a_im, r_b_re, r_b_im, r_w_re, r_w_im, test_label);
        end
        $display("==================================================");
        $display("SIMULATION COMPLETE");
        $display("Passed : %0d", passed_tests);
        $display("Failed : %0d", failed_tests);
        $display("==================================================");
        $finish;
    end
endmodule