`timescale 1ns / 1ps

module convolution_layer (
    input wire clock_signal,
    input wire reset_signal,
    input wire start_convolution_signal,
    output reg [9:0] image_memory_address,
    input wire [7:0] image_pixel_data,
    output wire [6:0] weight_memory_address,
    input wire signed [7:0] weight_data,
    output wire [2:0] bias_memory_address,
    input wire signed [7:0] bias_data,
    output reg [12:0] output_memory_address,
    output reg [7:0] output_pixel_data,
    output reg output_write_enable,
    output reg layer_finished_signal
);
    // REGISTERS
    reg [2:0] filter_idx;
    reg [4:0] x;
    reg [4:0] y;
    reg [1:0] fx;
    reg [1:0] fy;
    reg signed [31:0] mac_accumulator;
    reg [2:0] current_state;
    wire signed [7:0] img_y =
        $signed({3'b000, y}) +
        $signed({6'b000000, fy}) -
        8'sd1;
    wire signed [7:0] img_x =
        $signed({3'b000, x}) +
        $signed({6'b000000, fx}) -
        8'sd1;
    wire out_of_bounds =
        (img_y < 0) ||
        (img_y > 27) ||
        (img_x < 0) ||
        (img_x > 27);
    assign weight_memory_address =
        (filter_idx * 9) +
        (fy * 3) +
        fx;
    assign bias_memory_address = filter_idx;
    always @(posedge clock_signal) begin
        if (reset_signal) begin
            current_state <= 0;
            filter_idx <= 0;

            x <= 0;
            y <= 0;

            fx <= 0;
            fy <= 0;

            mac_accumulator <= 0;
            image_memory_address <= 0;
            output_memory_address <= 0;
            output_pixel_data <= 0;
            output_write_enable <= 0;
            layer_finished_signal <= 0;
        end
        else begin
            output_write_enable <= 0;

            case(current_state)
            // IDLE
            0: begin
                layer_finished_signal <= 0;
                if(start_convolution_signal) begin
                    filter_idx <= 0;
                    x <= 0;
                    y <= 0;
                    fx <= 0;
                    fy <= 0;
                    mac_accumulator <= 0;
                    current_state <= 1;
                end
            end
            // REQUEST PIXEL
            1: begin

                if(out_of_bounds) begin
                    current_state <= 3;
                end
                else begin
                    image_memory_address <=
                        (img_y * 28) + img_x;
                    current_state <= 2;
                end
            end
            // WAIT FOR BRAM
            2: begin
                current_state <= 3;
            end
            // MAC OPERATION
            3: begin
                if(!out_of_bounds) begin

                    mac_accumulator <=
                        mac_accumulator +
                        ($signed({1'b0,image_pixel_data})
                         * weight_data);
                end
                if(fx == 2) begin
                    fx <= 0;
                    if(fy == 2) begin
                        current_state <= 4;
                    end
                    else begin
                        fy <= fy + 1;
                        current_state <= 1; // FIX: Loop back for next pixel
                    end
                end
                else begin
                    fx <= fx + 1;
                    current_state <= 1; // FIX: Loop back for next pixel
                end
            end
            4: begin
                // 1. Shift by 8 to match bias scale
                // 2. Add bias
                // 3. Shift by 7 to return to normal scale
                
                if ( ((($signed(mac_accumulator) >>> 8) + $signed(bias_data)) >>> 7) < 0 )
                    output_pixel_data <= 8'd0;
                    
                else if ( ((($signed(mac_accumulator) >>> 8) + $signed(bias_data)) >>> 7) > 255 )
                    output_pixel_data <= 8'd255;
                    
                else
                    output_pixel_data <= ((($signed(mac_accumulator) >>> 8) + $signed(bias_data)) >>> 7);

                output_memory_address <=
                    (filter_idx * 784) +
                    (y * 28) +
                    x;

                output_write_enable <= 1'b1;
                mac_accumulator <= 0;
                fx <= 0;
                fy <= 0;
                if(x == 27) begin
                    x <= 0;
                    if(y == 27) begin
                        y <= 0;
                        if(filter_idx == 7) begin
                            current_state <= 5;
                        end
                        else begin
                            filter_idx <= filter_idx + 1;
                            current_state <= 1;
                        end
                    end
                    else begin
                        y <= y + 1;
                        current_state <= 1;
                    end
                end
                else begin
                    x <= x + 1;
                    current_state <= 1;
                end
            end
            5: begin
                layer_finished_signal <= 1'b1;
            end
            default: begin
                current_state <= 0;
            end
            endcase
        end // end else (reset)
    end // end always @(posedge clock_signal)
endmodule