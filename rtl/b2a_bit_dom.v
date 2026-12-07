// ============================================================================
// Glitch-robust first-order Boolean->Arithmetic conversion of ONE bit (rev. 2).
//
// Input : Boolean shares x0, x1 of a bit x = x0 ^ x1.
// Output: arithmetic shares a0, a1 (mod 2^W) with a0 + a1 = x.
//
// Uses x0 ^ x1 = x0 + x1 - 2*x0*x1 = x0*(1-2*x1) + x1, with the domain-0 share
// first masked arithmetically by a fresh W-bit random r1:
//   stage 1 (registered):  y0 = x0 - r1      y1 = r1      x1q = x1
//   stage 2 (registered):  a0 = y0*(1-2*x1q) + r2
//                          a1 = y1*(1-2*x1q) + x1q - r2
//   a0 + a1 = (x0 - r1 + r1)(1-2*x1) + x1 = x0 ^ x1.
// Glitch-extended cones of every register input:
//   y0 : {x0, r1}          (domain 0 + randomness)
//   y1 : {r1}, x1q : {x1}  (domain 1)
//   a0 : {y0, x1q, r2}     -- y0 is uniform and independent of x0 (r1 hidden),
//                             so {y0, x1q} is independent of x
//   a1 : {y1, x1q, r2}     (domain 1 + randomness)
// No cone contains both x0 and x1. This replaces the rev.-1 use of Goubin's
// value-secure B2A, whose combinational subtractors see both input shares and
// which PROLEAD flags under glitch-extended probing without probing-set
// minimisation. Latency 2 cycles, fully pipelined (one bit per cycle).
// Randomness: r1, r2 fresh W-bit values every cycle (2W bits per bit).
// ============================================================================
`timescale 1ns/1ps

module b2a_bit_dom #(parameter W = 12) (
    input  wire         clk,
    input  wire         x0, x1,
    input  wire [W-1:0] r1, r2,
    output reg  [W-1:0] a0, a1
);
    reg [W-1:0] y0, y1;
    reg         x1q;
    always @(posedge clk) begin
        y0  <= {{(W-1){1'b0}}, x0} - r1;
        y1  <= r1;
        x1q <= x1;
    end
    wire [W-1:0] t0 = x1q ? (~y0 + 1'b1) : y0;   // y0*(1-2*x1q)
    wire [W-1:0] t1 = x1q ? (~y1 + 1'b1) : y1;   // y1*(1-2*x1q)
    always @(posedge clk) begin
        a0 <= t0 + r2;
        a1 <= t1 + {{(W-1){1'b0}}, x1q} - r2;
    end
endmodule
