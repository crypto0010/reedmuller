// First-order masked MUX: m = cond ? x : y  (m = y ^ (cond_rep & (x^y))).
// cond is a 1-bit Boolean-shared select; x,y,m are W-bit Boolean-shared.
// One DOM-AND (1-cycle); y is registered to align with the DOM latency.
`timescale 1ns/1ps
module sec_mux_dom #(parameter W = 12) (
    input  wire         clk,
    input  wire         c0, c1,                 // 1-bit shared condition
    input  wire [W-1:0] x0, x1, y0, y1,
    input  wire [W-1:0] r,                       // fresh randomness
    output wire [W-1:0] m0, m1
);
    wire [W-1:0] cr0 = c0 ? {W{1'b1}} : {W{1'b0}};   // replicate cond share to W bits
    wire [W-1:0] cr1 = c1 ? {W{1'b1}} : {W{1'b0}};
    wire [W-1:0] t0 = x0 ^ y0, t1 = x1 ^ y1;
    wire [W-1:0] a0, a1;
    sec_and_dom #(.W(W)) u_and (.clk(clk), .a0(cr0),.a1(cr1),.b0(t0),.b1(t1),.r(r),.c0(a0),.c1(a1));
    reg [W-1:0] y0q, y1q;
    always @(posedge clk) begin y0q <= y0; y1q <= y1; end   // align with DOM 1-cy
    assign m0 = y0q ^ a0;
    assign m1 = y1q ^ a1;
endmodule
