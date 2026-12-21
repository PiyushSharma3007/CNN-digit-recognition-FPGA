`timescale 1ns / 1ps

module buffer_module (
    input wire clock,
    input wire [12:0] write_addr,
    input wire [7:0] write_data,
    input wire write_en,
    input wire [12:0] read_addr,
    output wire [7:0] read_data 
);
    reg [7:0] ram [0:8191];
    integer i;
    initial begin
        for(i = 0; i < 8192; i = i + 1)
            ram[i] = 8'd0;
    end

    // Clocked process for WRITING only
    always @(posedge clock) begin
        if (write_en)
            ram[write_addr] <= write_data;
    end

    // Asynchronous process for READING 
    assign read_data = ram[read_addr]; 

endmodule