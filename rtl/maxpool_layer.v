`timescale 1ns / 1ps

module maxpool_layer (
    input wire clock_signal,
    input wire reset_signal,
    input wire start_pooling_signal,
    // Connections to the Convolution BRAM (Reading)
    output reg [12:0] input_memory_address,
    input wire [7:0] input_pixel_data, 
    // Connections to the MaxPool BRAM (Writing)
    output reg [10:0] output_memory_address,
    output reg [7:0] output_pixel_data,
    output reg output_write_enable,
    output reg layer_finished_signal
);
    // --- INTERNAL COUNTERS ---
    reg [2:0] filter_idx;
    reg [3:0] out_y;
    reg [3:0] out_x;
    // --- INTERNAL REGISTERS ---
    reg [7:0] p1, p2, p3, p4; 
    reg [3:0] current_state; 
    // --- ADDRESS MATH ---
    wire [4:0] in_y = {out_y, 1'b0}; 
    wire [4:0] in_x = {out_x, 1'b0};
    wire [12:0] filter_offset = filter_idx * 784; 
    
    wire [12:0] addr_p1 = filter_offset + (in_y * 28) + in_x;
    wire [12:0] addr_p2 = filter_offset + (in_y * 28) + (in_x + 1);
    wire [12:0] addr_p3 = filter_offset + ((in_y + 1) * 28) + in_x;
    wire [12:0] addr_p4 = filter_offset + ((in_y + 1) * 28) + (in_x + 1);

    // --- MAXIMUM COMPARATOR LOGIC ---
    reg [7:0] max_top_row, max_bottom_row, final_max;
    always @(*) begin
        max_top_row    = (p1 > p2) ? p1 : p2;
        max_bottom_row = (p3 > p4) ? p3 : p4;
        final_max      = (max_top_row > max_bottom_row) ? max_top_row : max_bottom_row;
    end

    // --- STATE MACHINE ---
    always @(posedge clock_signal) begin
        if (reset_signal) begin
            current_state <= 0;
            filter_idx <= 0; out_y <= 0; out_x <= 0;
            output_write_enable <= 0;
            layer_finished_signal <= 0;
        end else begin
            output_write_enable <= 0; 
            
            case (current_state)
                0: begin // IDLE
                    if (start_pooling_signal) begin
                        current_state <= 1;
                        filter_idx <= 0; out_y <= 0; out_x <= 0;
                        layer_finished_signal <= 0;
                    end
                end
                // --- SYNCHRONIZED READ SEQUENCE ---
                1: begin input_memory_address <= addr_p1; current_state <= 2; end
                2: current_state <= 3; // WAIT for BRAM
                3: begin p1 <= input_pixel_data; input_memory_address <= addr_p2; current_state <= 4; end
                4: current_state <= 5; // WAIT for BRAM
                5: begin p2 <= input_pixel_data; input_memory_address <= addr_p3; current_state <= 6; end
                6: current_state <= 7; // WAIT for BRAM
                7: begin p3 <= input_pixel_data; input_memory_address <= addr_p4; current_state <= 8; end
                8: current_state <= 9; // WAIT for BRAM
                9: begin p4 <= input_pixel_data; current_state <= 10; 
                end
                10: begin // WRITE MAX VALUE & INCREMENT
                    output_pixel_data <= final_max;
                    output_memory_address <= (filter_idx * 196) + (out_y * 14) + out_x;
                    output_write_enable <= 1'b1;
                    if (out_x == 13) begin
                        out_x <= 0;
                        if (out_y == 13) begin
                            out_y <= 0;
                            if (filter_idx == 7) current_state <= 11;
                            else begin filter_idx <= filter_idx + 1; current_state <= 1; end
                        end else begin out_y <= out_y + 1; current_state <= 1; end
                    end else begin out_x <= out_x + 1; current_state <= 1; end
                end
                11: begin // DONE
                    layer_finished_signal <= 1'b1;
                end
            endcase
        end
    end
endmodule
