// First-order Boolean->Arithmetic conversion (Goubin 2001), matching the
// verified hqc/masked_gadgets.goubin_b2a. Input Boolean shares (x0=xp, x1=r) of
// x; output arithmetic shares (a0, a1) with (a0 + a1) mod 2^W == x.
//   t = ((xp^G) - G) ^ xp ;  g = G^r ;  a = ((xp^g) - g) ^ t ;  (a0,a1)=(a,r)
// G is a fresh W-bit random. Output registered (1-cycle latency).
//
// NOTE: this is the value-secure Goubin construction. Glitch-robustness in the
// robust-probing model is to be confirmed by PROLEAD in Phase 3; if it flags
// the combinational subtractors, swap for a DOM masked-adder B2A.
`timescale 1ns/1ps

module b2a_dom #(parameter W = 12) (
    input  wire         clk,
    input  wire [W-1:0] x0, x1,        // Boolean shares (xp, r)
    input  wire [W-1:0] gamma,         // fresh random
    output reg  [W-1:0] a0, a1
);
    wire [W-1:0] t1 = (x0 ^ gamma) - gamma;
    wire [W-1:0] t  = t1 ^ x0;
    wire [W-1:0] g  = gamma ^ x1;
    wire [W-1:0] aa1 = (x0 ^ g) - g;
    wire [W-1:0] aa  = aa1 ^ t;
    always @(posedge clk) begin
        a0 <= aa;
        a1 <= x1;
    end
endmodule
