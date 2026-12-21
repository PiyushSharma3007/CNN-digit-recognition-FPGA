`timescale 1ns / 1ps
module testbench();
    // --- TESTBENCH SIGNALS ---
    reg clock_signal;
    reg reset_signal;
    reg start_system_signal;
    wire [3:0] final_prediction;
    wire system_finished;
    // --- INSTANTIATE DUT (Device Under Test) ---
    top_module dut (
        .clock_signal(clock_signal),
        .reset_signal(reset_signal),
        .start_system_signal(start_system_signal),
        .final_prediction(final_prediction),
        .system_finished(system_finished)
    );
    // --- CLOCK GENERATION ---
    initial begin
        clock_signal = 0;
        // 20ns period -> 50MHz clock frequency
        forever #10 clock_signal = ~clock_signal; 
    end
    // --- TEST SEQUENCE ---
    initial begin
        $display("[%0t] Starting Simulation...", $time);
        // 1. Initial State & Reset Phase
        reset_signal = 1;
        start_system_signal = 0;
        // Load the memory files using ABSOLUTE paths with forward slashes
        $readmemh("test_image.hex", dut.image_input_bram);
        $readmemh("conv_weights.hex", dut.conv_weight_rom);
        $readmemh("conv_biases.hex", dut.conv_bias_rom);
        $readmemh("fc_weights.hex", dut.fc_weight_rom);
        $readmemh("fc_biases.hex", dut.fc_bias_rom);

        // Hold reset high for 100ns to allow all registers to clear
        #100; 
        $display("--- MEMORY CHECK ---");
        $display("Pixel 0: %h", dut.image_input_bram[0]);
        $display("Conv W 0: %h", dut.conv_weight_rom[0]);
        $display("Conv B 0: %h", dut.conv_bias_rom[0]);
        $display("FC W 0: %h", dut.fc_weight_rom[0]);
        $display("FC B 0: %h", dut.fc_bias_rom[0]);
        $display("--------------------");
        // --- THE LIE DETECTOR (Deep Check) ---
        $display("--- MEMORY CHECK ---");
        $display("Pixel 0: %h", dut.image_input_bram[0]);
        $display("Pixel 783: %h", dut.image_input_bram[783]); 
        
        $display("Conv W 0: %h", dut.conv_weight_rom[0]);
        $display("Conv W 71: %h", dut.conv_weight_rom[71]);   
        
        $display("Conv B 0: %h", dut.conv_bias_rom[0]);
        $display("Conv B 7: %h", dut.conv_bias_rom[7]);       
        $display("--------------------");
        // Synchronize to the negative edge to cleanly release reset
        @(negedge clock_signal);
        reset_signal = 0; 
        $display("[%0t] System Reset Released.", $time);
        
        // 2. The Start Pulse
        repeat(5) @(posedge clock_signal);
        @(negedge clock_signal);
        start_system_signal = 1;
        $display("[%0t] Start Signal Asserted!", $time);
        // Hold for exactly ONE clock cycle, then pull down
        @(negedge clock_signal);
        start_system_signal = 0;
        $display("[%0t] Start Signal De-asserted. Processing...", $time);
        // 3. Wait for the pipeline to finish!
        @(posedge system_finished);
        $display("[%0t] --- SIMULATION COMPLETE ---", $time);
        $display("PREDICTED DIGIT: %d", final_prediction);
        // Wait a few cycles before ending so the waveform doesn't cut off abruptly
        #50;
        // --- THE SCOREBOARD DUMP ---
        $display("--- NEURAL NETWORK SCORES ---");
        $display("Digit 0: %d", dut.class_inst.score_bank[0]);
        $display("Digit 1: %d", dut.class_inst.score_bank[1]);
        $display("Digit 2: %d", dut.class_inst.score_bank[2]);
        $display("Digit 3: %d", dut.class_inst.score_bank[3]);
        $display("Digit 4: %d", dut.class_inst.score_bank[4]);
        $display("Digit 5: %d", dut.class_inst.score_bank[5]);
        $display("Digit 6: %d", dut.class_inst.score_bank[6]);
        $display("Digit 7: %d", dut.class_inst.score_bank[7]);
        $display("Digit 8: %d", dut.class_inst.score_bank[8]);
        $display("Digit 9: %d", dut.class_inst.score_bank[9]);
        $finish;
        
    end

endmodule
