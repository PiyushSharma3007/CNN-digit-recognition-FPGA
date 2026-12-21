`timescale 1ns / 1ps
module fully_connected_layer (
    input wire clock_signal,
    input wire reset_signal,
    input wire start_fc_signal,
    // Connections to the MaxPool BRAM (Reading)
    output reg [10:0] input_memory_address, // 0 to 1567
    input wire [7:0] input_pixel_data,         
    // Connections to the Weights/Bias ROMs
    output wire [13:0] weight_memory_address, // 0 to 15679
    input wire signed [7:0] weight_data,   
    output wire [3:0] bias_memory_address,    // 0 to 9
    input wire signed [7:0] bias_data,        // Signed 8-bit from MATLAB
    // Connections to the Final Output Registers
    output reg [3:0] output_neuron_address,   // Digit 0 through 9
    output reg signed [31:0] output_score_data,
    output reg output_write_enable,
    
    output reg layer_finished_signal
);

    // --- INTERNAL COUNTERS ---
    reg [3:0] current_neuron;       // 0 to 9 (The digit we are scoring)
    reg [10:0] input_pixel_index;   // 0 to 1567 (The flattened 1D image)
    
    // --- INTERNAL REGISTERS ---
    reg signed [31:0] math_accumulator; 
    reg [2:0] current_state;

    // --- CONTINUOUS ADDRESS ROUTING ---
    assign weight_memory_address = (current_neuron * 1568) + input_pixel_index;
    assign bias_memory_address = current_neuron;

    // --- STATE MACHINE ---
    always @(posedge clock_signal) begin
        if (reset_signal) begin
            current_state <= 0;
            current_neuron <= 0;
            input_pixel_index <= 0;
            math_accumulator <= 0;
            output_write_enable <= 0;
            layer_finished_signal <= 0;
        end else begin
            output_write_enable <= 0; // Default to zero to prevent accidental writes
            
            case (current_state)
                0: begin // IDLE
                    if (start_fc_signal) begin
                        current_state <= 1;
                        current_neuron <= 0;
                        input_pixel_index <= 0;
                        math_accumulator <= 0;
                        layer_finished_signal <= 0;
                    end
                end
                
                1: begin // REQUEST DATA FROM MEMORY
                    input_memory_address <= input_pixel_index;
                    current_state <= 2;
                end
                
                2: begin // WAIT FOR BRAM / ROM TO RESPOND
                    // Physical memory requires 1 clock cycle to fetch the data
                    current_state <= 3;
                end
                
                3: begin 
                    math_accumulator <= math_accumulator + ($signed({1'b0, input_pixel_data}) * weight_data);
                    
                    if (input_pixel_index == 1567) begin
                        // Finished all pixels for this digit, move to add the bias
                        current_state <= 4;
                    end else begin
                        // Move to the next pixel
                        input_pixel_index <= input_pixel_index + 1;
                        current_state <= 1;
                    end
                end
                
                4: begin // APPLY BIAS & WRITE OUTPUT
                    output_score_data <= math_accumulator + bias_data;
                    output_neuron_address <= current_neuron; 
                    output_write_enable <= 1'b1;
                    
                    // Reset accumulator for the next digit
                    math_accumulator <= 0;
                    input_pixel_index <= 0;
                    
                    if (current_neuron == 9) begin
                        current_state <= 5; // Layer fully complete
                    end else begin
                        current_neuron <= current_neuron + 1;
                        current_state <= 1;
                    end
                end
                
                5: begin // DONE
                    layer_finished_signal <= 1'b1;
                end
            endcase
        end
    end
endmodule