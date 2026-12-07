// Self-checking noisy-codeword testbench, all decoder variants.
// Select the DUT with one define: V_COMB, V_FOLDED_RF, V_FOLDED_LUTRAM,
// V_STREAM, V_MASKED_V1, V_MASKED_V2.  Vectors from hqc/gen_noisy_vectors.py:
// 2,048 within the decoding radius (t = 0..95) + 256 beyond (t = 96..191),
// expected = bit-exact reference decoder output. Also reports the per-decode
// latency in clock cycles (start -> done).
`timescale 1ns/1ps
module tb_noisy;
    localparam MULT=3, N=128*3, NV=2304;
    reg clk=0, rst_n=0, start=0;
    reg [N-1:0] cw, cw0, cw1;
    reg [63:0] rnd = 64'h0123_4567_89AB_CDEF;
    wire done;
    wire [7:0] byte_out;
    always #5 clk = ~clk;
    // fresh pseudo-random masking stream every cycle (xorshift64)
    always @(posedge clk) begin : xs
        reg [63:0] t; t = rnd ^ (rnd << 13); t = t ^ (t >> 7); rnd <= t ^ (t << 17);
    end

`ifdef V_COMB
    rm_decoder #(.MULT(MULT)) dut (.cw(cw), .byte_out(byte_out));
    // done must rise AFTER start is released (TB waits for @(posedge done) then);
    // the decoder itself is combinational, the 2-cycle handshake is TB-only.
    reg dq=0, dq2=0; always @(posedge clk) begin dq <= start; dq2 <= dq; end
    assign done = dq2;
    localparam string NAME = "combinational (unrolled)";
`elsif V_FOLDED_RF
    wire busy;
    rm_decoder_folded #(.MULT(MULT)) dut (.clk(clk),.rst_n(rst_n),.start(start),
        .cw(cw),.busy(busy),.done(done),.byte_out(byte_out));
    localparam string NAME = "folded register-file";
`elsif V_FOLDED_LUTRAM
    wire busy;
    rm_decoder_bram #(.MULT(MULT)) dut (.clk(clk),.rst_n(rst_n),.start(start),
        .cw(cw),.busy(busy),.done(done),.byte_out(byte_out));
    localparam string NAME = "folded registered/LUTRAM";
`elsif V_STREAM
    wire busy;
    rm_decoder_stream #(.MULT(MULT)) dut (.clk(clk),.rst_n(rst_n),.start(start),
        .cw(cw),.busy(busy),.done(done),.byte_out(byte_out));
    localparam string NAME = "folded streaming (SRL)";
`elsif V_GATE
    // gate-level netlist (PROLEAD library) of masked_rm_decoder_v2, no parameters
    wire [7:0] b0, b1;
    masked_rm_decoder_v2 dut (.clk(clk),.rst_n(rst_n),.start(start),
        .cw0(cw0),.cw1(cw1),.rnd_in(rnd),.done(done),.byte0(b0),.byte1(b1));
    assign byte_out = b0 ^ b1;
    localparam string NAME = "masked rev.2 gate netlist";
`elsif V_MASKED_V1
    wire [7:0] b0, b1;
    masked_rm_decoder #(.MULT(MULT)) dut (.clk(clk),.rst_n(rst_n),.start(start),
        .cw0(cw0),.cw1(cw1),.rnd_in(rnd),.done(done),.byte0(b0),.byte1(b1));
    assign byte_out = b0 ^ b1;
    localparam string NAME = "masked rev.1 (shared FHT)";
`else
    wire [7:0] b0, b1;
    masked_rm_decoder_v2 #(.MULT(MULT)) dut (.clk(clk),.rst_n(rst_n),.start(start),
        .cw0(cw0),.cw1(cw1),.rnd_in(rnd),.done(done),.byte0(b0),.byte1(b1));
    assign byte_out = b0 ^ b1;
    localparam string NAME = "masked rev.2 (domain-separated)";
`endif

    reg [N-1:0] cwrom [0:NV-1];
    reg [N-1:0] c0rom [0:NV-1];
    reg [N-1:0] c1rom [0:NV-1];
    reg [7:0]   erom  [0:NV-1];
    integer i, err_in, err_out, cyc, lat_min, lat_max;
    reg counting = 0;
    always @(posedge clk) if (counting) cyc <= cyc + 1;
    // watchdog: a decode never takes more than ~13.2k cycles
    always @(posedge clk) if (counting && cyc > 20000) begin
        $display("HANG: done not asserted after %0d cycles (vector %0d), done=%b", cyc, i, done);
        $finish;
    end

    initial begin
        $readmemh("nv_cw.mem", cwrom);
        $readmemh("nv_cw0.mem", c0rom);
        $readmemh("nv_cw1.mem", c1rom);
        $readmemh("nv_exp.mem", erom);
        err_in = 0; err_out = 0; lat_min = 1<<30; lat_max = 0;
        repeat(3) @(negedge clk); rst_n = 1; @(negedge clk);
        for (i = 0; i < NV; i = i + 1) begin
            cw = cwrom[i]; cw0 = c0rom[i]; cw1 = c1rom[i];
            @(negedge clk); start = 1; cyc = 0; counting = 1;
            @(negedge clk); start = 0;
            @(posedge done); counting = 0;
            @(negedge clk);
            if (cyc < lat_min) lat_min = cyc;
            if (cyc > lat_max) lat_max = cyc;
`ifdef V_GATE
            if ((i % 64) == 0) $display("PROGRESS i=%0d lat=%0d out=%02x exp=%02x t=%0t", i, cyc, byte_out, erom[i], $time);
`endif
            if (byte_out !== erom[i]) begin
                if ((i % 9) == 8) err_out = err_out + 1; else err_in = err_in + 1;
                if (err_in + err_out <= 10)
                    $display("  MISMATCH i=%0d got %02x exp %02x", i, byte_out, erom[i]);
            end
        end
        $display("VARIANT: %s", NAME);
        $display("LATENCY_CYCLES: min=%0d max=%0d", lat_min, lat_max);
        $display("WITHIN_RADIUS (t<=95): %0d/2048 correct", 2048 - err_in);
        $display("BEYOND_RADIUS (t>95, vs reference): %0d/256 bit-exact", 256 - err_out);
        if (err_in + err_out == 0) $display("RESULT: PASS (%0d/%0d)", NV, NV);
        else $display("RESULT: FAIL (%0d mismatches)", err_in + err_out);
        $finish;
    end
endmodule
