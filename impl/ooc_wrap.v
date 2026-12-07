// Out-of-context timing wrapper: every decoder core is placed
// between input and output registers on ONE clock, so WNS/Fmax of all variants
// are measured under the same constraint. Select the core with a define.
`timescale 1ns/1ps
module ooc_wrap (
    input  wire         clk, rst_n, start_i,
    input  wire [383:0] cw_i, cw1_i,
    input  wire [63:0]  rnd_i,
    output reg          done_o,
    output reg  [7:0]   byte_o
);
    reg [383:0] cw, cw1; reg [63:0] rnd; reg start;
    always @(posedge clk) begin cw <= cw_i; cw1 <= cw1_i; rnd <= rnd_i; start <= start_i; end
    wire done; wire [7:0] b0, b1;
`ifdef V_COMB
    rm_decoder #(.MULT(3)) core (.cw(cw), .byte_out(b0));
    assign b1 = 8'd0; reg dq; always @(posedge clk) dq <= start; assign done = dq;
`elsif V_FOLDED_RF
    wire busy;
    rm_decoder_folded #(.MULT(3)) core (.clk(clk),.rst_n(rst_n),.start(start),.cw(cw),
        .busy(busy),.done(done),.byte_out(b0)); assign b1 = 8'd0;
`elsif V_FOLDED_LUTRAM
    wire busy;
    rm_decoder_bram #(.MULT(3)) core (.clk(clk),.rst_n(rst_n),.start(start),.cw(cw),
        .busy(busy),.done(done),.byte_out(b0)); assign b1 = 8'd0;
`elsif V_STREAM
    wire busy;
    rm_decoder_stream #(.MULT(3)) core (.clk(clk),.rst_n(rst_n),.start(start),.cw(cw),
        .busy(busy),.done(done),.byte_out(b0)); assign b1 = 8'd0;
`elsif V_MASKED_V1
    masked_rm_decoder #(.MULT(3)) core (.clk(clk),.rst_n(rst_n),.start(start),
        .cw0(cw),.cw1(cw1),.rnd_in(rnd),.done(done),.byte0(b0),.byte1(b1));
`else
    masked_rm_decoder_v2 #(.MULT(3)) core (.clk(clk),.rst_n(rst_n),.start(start),
        .cw0(cw),.cw1(cw1),.rnd_in(rnd),.done(done),.byte0(b0),.byte1(b1));
`endif
    always @(posedge clk) begin done_o <= done; byte_o <= b0 ^ b1; end
endmodule
