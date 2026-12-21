`timescale 1ns / 1ps
module classification_layer (
    input wire clock_signal,
    input wire reset_signal,
    input wire start_classification_signal,
    // Input from FC Layer scores
    input wire [3:0] neuron_address,
    input wire signed [31:0] neuron_score,
    input wire score_write_enable,
    // Final output
    output reg [3:0] final_prediction,
    output reg layer_finished_signal
);
    // Internal memory to hold the 10 scores
    reg signed [31:0] score_bank [0:9];
    reg [3:0] i;
    reg signed [31:0] max_score;
    reg [2:0] current_state;

    always @(posedge clock_signal) begin
        if (reset_signal) begin
            current_state <= 0;
            i <= 0;
            max_score <= -32'sd2147483648; // Smallest possible 32-bit signed number
            final_prediction <= 0;
            layer_finished_signal <= 0;
        end else begin
            // 1. Capture scores as they come in from FC layer
            if (score_write_enable) begin
                score_bank[neuron_address] <= neuron_score;
            end
            
            case (current_state)
                0: begin // IDLE: Wait for signal
                    if (start_classification_signal) begin
                        i <= 0;
                        max_score <= -32'sd2147483648;
                        current_state <= 1;
                    end
                end                
                1: begin // COMPARE
                    if (score_bank[i] > max_score) begin
                        max_score <= score_bank[i];
                        final_prediction <= i;
                    end
                    if (i == 9) current_state <= 2;
                    else i <= i + 1;
                end
                2: begin // FINISH
                    layer_finished_signal <= 1'b1;
                end
            endcase
        end
    end
endmodule