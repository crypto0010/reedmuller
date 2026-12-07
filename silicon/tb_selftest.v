`timescale 1ns/1ps
// xsim check of the silicon self-test top (NO_VIO): runs ~40 vectors.
module tb_selftest;
    reg clk = 0, rst_n = 0; wire [3:0] led;
    always #5 clk = ~clk;
    mdec_v2_selftest_top dut (.clk(clk), .rst_n(rst_n), .led(led));
    initial begin
        #100 rst_n = 1;
        wait (dut.n_total == 40);
        #20;
        $display("SELFTEST total=%0d in_radius=%0d mis_truth=%0d mis_ref=%0d beyond_diff=%0d ref_truth=%0d wmin=%0d wmax=%0d",
            dut.n_total, dut.n_in, dut.n_mis_truth, dut.n_mis_ref, dut.n_beyond_diff,
            dut.n_ref_truth, dut.wmin, dut.wmax);
        $finish;
    end
endmodule
