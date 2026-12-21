`timescale 1ns / 1ps
module top_module (
    input wire clock_signal,
    input wire reset_signal,
    input wire start_system_signal,
    output wire [3:0] final_prediction,
    output wire system_finished
);
    // --- SHARED MEMORY ARRAYS ---
    reg [7:0] image_input_bram [0:783];
    reg signed [7:0] conv_weight_rom [0:71];
    reg signed [7:0] conv_bias_rom   [0:7];
    reg signed [7:0] fc_weight_rom   [0:15679];
    reg signed [7:0] fc_bias_rom     [0:9];
    // --- INTERNAL ROUTING WIRES ---
    wire [9:0] conv_to_input_addr;
    reg  [7:0] input_to_conv_data;
    wire [6:0] conv_w_addr; wire [2:0] conv_b_addr;
    wire conv_write_enable, conv_done;
    wire [12:0] conv_to_pool_addr, pool_read_addr;
    wire [7:0]  conv_to_pool_data, pool_read_data;
 
    wire [10:0] pool_to_fc_addr, fc_read_addr;
    wire [7:0]  pool_to_fc_data, fc_read_data;
    wire [12:0] pool_to_fc_addr_ext;
    wire [12:0] fc_read_addr_ext;
    assign pool_to_fc_addr_ext = {2'b00, pool_to_fc_addr};
    assign fc_read_addr_ext    = {2'b00, fc_read_addr};

    wire pool_write_enable, pool_done;
    wire [13:0] fc_w_addr; wire [3:0] fc_b_addr;
    wire [3:0] fc_to_class_addr; wire signed [31:0] fc_to_class_score;
    wire fc_write_enable, fc_done;

    // --- MEMORY DATA MAPPING ---
    always @(posedge clock_signal) 
        input_to_conv_data <= image_input_bram[conv_to_input_addr];

    // --- INTER-LAYER BUFFERS ---
    buffer_module conv_pool_buffer (
        .clock(clock_signal),
        .write_addr(conv_to_pool_addr), .write_data(conv_to_pool_data), .write_en(conv_write_enable),
        .read_addr(pool_read_addr), .read_data(pool_read_data)
    );

    buffer_module pool_fc_buffer (
        .clock(clock_signal),
        .write_addr(pool_to_fc_addr_ext),
        .write_data(pool_to_fc_data),
        .write_en(pool_write_enable),
        .read_addr(fc_read_addr_ext),
        .read_data(fc_read_data)
    );

    // --- LAYER INSTANTIATIONS ---
    convolution_layer conv_inst (
        .clock_signal(clock_signal), .reset_signal(reset_signal),
        .start_convolution_signal(start_system_signal),
        .image_memory_address(conv_to_input_addr), .image_pixel_data(input_to_conv_data),
        .weight_memory_address(conv_w_addr), .weight_data(conv_weight_rom[conv_w_addr]),
        .bias_memory_address(conv_b_addr), .bias_data(conv_bias_rom[conv_b_addr]),
        .output_memory_address(conv_to_pool_addr), .output_pixel_data(conv_to_pool_data),
        .output_write_enable(conv_write_enable), .layer_finished_signal(conv_done)
    );

    // --- RESET-AWARE PULSE GENERATOR ---
    reg conv_done_d1;
    wire conv_done_pulse;
    always @(posedge clock_signal) begin
        if (reset_signal) conv_done_d1 <= 0;
        else              conv_done_d1 <= conv_done;
    end
    assign conv_done_pulse = (conv_done && !conv_done_d1); 
    maxpool_layer pool_inst (
        .clock_signal(clock_signal), 
        .reset_signal(reset_signal),
        .start_pooling_signal(conv_done_pulse),
        .input_memory_address(pool_read_addr), .input_pixel_data(pool_read_data),
        .output_memory_address(pool_to_fc_addr), .output_pixel_data(pool_to_fc_data),
        .output_write_enable(pool_write_enable), .layer_finished_signal(pool_done)
    );
    fully_connected_layer fc_inst (
        .clock_signal(clock_signal), .reset_signal(reset_signal),
        .start_fc_signal(pool_done),
        .input_memory_address(fc_read_addr), .input_pixel_data(fc_read_data),
        .weight_memory_address(fc_w_addr), .weight_data(fc_weight_rom[fc_w_addr]),
        .bias_memory_address(fc_b_addr), .bias_data(fc_bias_rom[fc_b_addr]),
        .output_neuron_address(fc_to_class_addr), .output_score_data(fc_to_class_score),
        .output_write_enable(fc_write_enable), .layer_finished_signal(fc_done)
    );
    classification_layer class_inst (
        .clock_signal(clock_signal), .reset_signal(reset_signal),
        .start_classification_signal(fc_done),
        .neuron_address(fc_to_class_addr), .neuron_score(fc_to_class_score),
        .score_write_enable(fc_write_enable), .final_prediction(final_prediction),
        .layer_finished_signal(system_finished)
    );

endmodule