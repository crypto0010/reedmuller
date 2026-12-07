// ============================================================================
// First-order DOM-AND (Domain-Oriented Masking, Gross et al.) -- bitwise over W.
// Glitch-robust masked AND: c = a & b, with a=a0^a1, b=b0^b1, c=c0^c1.
//
//   inner terms  : a0&b0 , a1&b1
//   cross terms  : (a0&b1)^r , (a1&b0)^r   <- masked with fresh r, then REGISTERED
//   output       : c0 = reg(a0&b0) ^ reg((a0&b1)^r)
//                  c1 = reg(a1&b1) ^ reg((a1&b0)^r)
// The register between the masked cross-domain product and the final XOR is what
// stops a glitch combining both input domains (first-order, robust-probing).
// Latency: 1 cycle. `r` must be fresh (independent) each evaluation.
// ============================================================================
`timescale 1ns/1ps

module sec_and_dom #(parameter W = 1) (
    input  wire         clk,
    input  wire [W-1:0] a0, a1, b0, b1,
    input  wire [W-1:0] r,
    output wire [W-1:0] c0, c1
);
    reg [W-1:0] inner0, inner1, cross0, cross1;
    always @(posedge clk) begin
        inner0 <= a0 & b0;
        inner1 <= a1 & b1;
        cross0 <= (a0 & b1) ^ r;     // mask BEFORE the register
        cross1 <= (a1 & b0) ^ r;
    end
    assign c0 = inner0 ^ cross0;
    assign c1 = inner1 ^ cross1;
endmodule
