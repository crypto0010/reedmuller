// Cycle-accurate stage breakdown of masked_rm_decoder_v2 (latency is data-
// independent: every loop has a fixed trip count).
`timescale 1ns/1ps
module tb_cycles_v2;
    reg clk=0, rst_n=0, start=0;
    reg [383:0] cw0=384'h0, cw1=384'h0;
    reg [63:0] rnd = 64'h0123_4567_89AB_CDEF;
    wire done; wire [7:0] b0,b1;
    always #5 clk=~clk;
    always @(posedge clk) rnd <= {rnd[62:0], rnd[63]^rnd[62]^rnd[60]^rnd[59]};
    masked_rm_decoder_v2 dut (.clk(clk),.rst_n(rst_n),.start(start),.cw0(cw0),.cw1(cw1),
        .rnd_in(rnd),.done(done),.byte0(b0),.byte1(b1));
    integer c=0, t_exp=-1, t_fht=-1, t_fp=-1, t_done=-1, fp_cyc0=-1, fp_cyc1=-1, ncoef=0;
    integer last_pop=-1;
    always @(posedge clk) begin
        c <= c + 1;
        if (dut.u_exp.done && t_exp<0) t_exp <= c;
        if (dut.fd0 && t_fht<0) t_fht <= c;
        if (dut.fp_start && t_fp<0) t_fp <= c;
        if (dut.fp_pop) begin
            if (ncoef==1) fp_cyc0 <= c - last_pop;
            if (ncoef==2) fp_cyc1 <= c - last_pop;
            last_pop <= c; ncoef <= ncoef + 1;
        end
        if (done && t_done<0) t_done <= c;
    end
    initial begin
        repeat(3) @(posedge clk); rst_n=1; @(negedge clk);
        c = 0; start=1; @(negedge clk); start=0;
        wait (t_done >= 0); #20;
        $display("CYC expand_done=%0d fht_done=%0d fp_start=%0d decode_done=%0d", t_exp, t_fht, t_fp, t_done);
        $display("CYC coef0->1=%0d coef1->2=%0d findpeaks=%0d", fp_cyc0, fp_cyc1, t_done - t_fp);
        $finish;
    end
endmodule
