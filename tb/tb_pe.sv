`timescale 1ns/1ps
module tb_pe;
    logic clk, rst;
    logic signed [15:0] pe_psum_in, pe_weight_in, pe_input_in;
    logic pe_accept_w_in, pe_valid_in, pe_switch_in, pe_enabled;
    logic signed [15:0] pe_psum_out, pe_weight_out, pe_input_out;
    logic pe_valid_out, pe_switch_out;

    pe #(.DATA_WIDTH(16)) dut (.*);

    initial begin clk = 0; forever #5 clk = ~clk; end

    initial begin
        $display("PE Testbench Start");
        rst = 1; pe_enabled = 0;
        pe_psum_in = 0; pe_weight_in = 0; pe_input_in = 0;
        pe_accept_w_in = 0; pe_valid_in = 0; pe_switch_in = 0;

        repeat(5) @(posedge clk);
        rst = 0; pe_enabled = 1;
        @(posedge clk);

        // Load weight 1.0 (Q8.8 format: 0x0100 = 1.0)
        pe_weight_in = 16'h0100;
        pe_accept_w_in = 1;
        @(posedge clk);
        pe_accept_w_in = 0;

        // Switch to activate weight
        pe_switch_in = 1;
        @(posedge clk);
        pe_switch_in = 0;
        @(posedge clk);

        // MAC: 1.0 * 2.0 + 0 = 2.0
        pe_input_in = 16'h0200;
        pe_psum_in = 16'h0000;
        pe_valid_in = 1;
        @(posedge clk);
        pe_valid_in = 0;
        repeat(2) @(posedge clk);

        $display("psum_out = 0x%04h (expected 0x0200)", pe_psum_out);
        if (pe_psum_out == 16'h0200)
            $display("PASS!");
        else
            $display("FAIL!");

        #100; $finish;
    end
endmodule
