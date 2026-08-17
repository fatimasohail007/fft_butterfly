`timescale 1ns / 1ps

module fft_controller (
    input  logic clk,
    input  logic rst,
    input  logic start,
    
    // Control Outputs to Datapath
    output logic ld_reg,
    output logic comb_en,
    output logic out_en,
    
    // Status Outputs
    output logic busy,
    output logic done
);

    typedef enum logic [2:0] {
        S_IDLE, S_LOAD, S_COMPUTE, S_BFLY, S_DONE
    } state_t;
    
    state_t state, next_state;

    // FSM State Register
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= S_IDLE;
        end else begin
            state <= next_state;
        end
    end

    // FSM Next State & Output Logic
    always_comb begin
        // Default assignments to prevent latches
        next_state = state;
        ld_reg  = 1'b0;
        comb_en = 1'b0;
        out_en  = 1'b0;
        busy    = 1'b1;
        done    = 1'b0;

        case (state)
            S_IDLE: begin
                busy = 1'b0;
                if (start) next_state = S_LOAD;
            end
            
            S_LOAD: begin
                ld_reg = 1'b1; // Trigger Input Registers
                next_state = S_COMPUTE;
            end
            
            S_COMPUTE: begin
                comb_en = 1'b1; // Trigger Pipeline Registers
                next_state = S_BFLY;
            end
            
            S_BFLY: begin
                out_en = 1'b1; // Trigger Output Registers
                next_state = S_DONE;
            end
            
            S_DONE: begin
                done = 1'b1;
                busy = 1'b0;
                next_state = S_IDLE;
            end
            
            default: next_state = S_IDLE;
        endcase
    end

endmodule