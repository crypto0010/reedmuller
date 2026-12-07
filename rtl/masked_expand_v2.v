// ============================================================================
// Masked ExpandAndSum, revision 2 (streaming, domain-separated).
// Input : duplicated codeword as two Boolean shares cw0, cw1 (128*MULT bits).
// Output: a stream of 128 arithmetic-share pairs (f0, f1), one per out_valid
//         pulse, in natural order j = 0..127, with
//         f0 + f1 = sum_c (1 - 2*cw[c*128+j])  (mod 2^W).
// Each copy-bit is converted by the glitch-robust b2a_bit_dom (2-cycle pipe,
// one bit per cycle); domain 0 accumulates (1 - 2*a0), domain 1 accumulates
// (-2*a1). Every accumulator value is uniform (a0, a1 are freshly masked), and
// the emitted pair is additionally refreshed with a fresh W-bit value.
// No F memory: f0 streams into the domain-0 FHT, f1 into the domain-1 FHT.
// Randomness per cycle: rnd[W-1:0] (r1), rnd[2W-1:W] (r2), rnd[3W-1:2W] (refresh).
// Latency: 128*MULT issue cycles + 3 = 387 cycles for MULT = 3.
// ============================================================================
`timescale 1ns/1ps

module masked_expand_v2 #(parameter MULT = 3, parameter W = 12) (
    input  wire                 clk, rst_n, start,
    input  wire [128*MULT-1:0]  cw0, cw1,
    input  wire [3*W-1:0]       rnd,
    output reg                  out_valid,
    output reg  [W-1:0]         f0, f1,
    output reg                  done
);
    localparam N = 128;
    reg        issuing;
    reg [6:0]  j;
    reg [2:0]  c;
    wire [8:0] idx = c * N + j;            // copy-bit position
    wire xb0 = cw0[idx];                   // domain-0 share bit
    wire xb1 = cw1[idx];                   // domain-1 share bit

    wire [W-1:0] a0, a1;
    b2a_bit_dom #(.W(W)) u_b2a (.clk(clk), .x0(xb0), .x1(xb1),
        .r1(rnd[W-1:0]), .r2(rnd[2*W-1:W]), .a0(a0), .a1(a1));

    // pipeline tags aligned with the 2-cycle B2A
    reg v1, v2, first1, first2, last1, last2, fin1, fin2;
    reg [W-1:0] acc0, acc1;
    wire [W-1:0] term0 = {{(W-1){1'b0}},1'b1} - {a0[W-2:0], 1'b0};   // 1 - 2*a0
    wire [W-1:0] term1 = {W{1'b0}} - {a1[W-2:0], 1'b0};              //   - 2*a1

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            issuing<=0; j<=0; c<=0; v1<=0; v2<=0; first1<=0; first2<=0;
            last1<=0; last2<=0; fin1<=0; fin2<=0; acc0<=0; acc1<=0;
            out_valid<=0; f0<=0; f1<=0; done<=0;
        end else begin
            out_valid <= 1'b0; done <= 1'b0;
            // ---- issue: one copy-bit per cycle, c fastest ----
            if (!issuing && start) begin issuing<=1'b1; j<=0; c<=0; end
            else if (issuing) begin
                if (c == MULT-1) begin
                    c <= 0;
                    if (j == N-1) issuing <= 1'b0; else j <= j + 7'd1;
                end else c <= c + 3'd1;
            end
            v1 <= issuing; first1 <= (c == 0); last1 <= (c == MULT-1);
            fin1 <= issuing && (c == MULT-1) && (j == N-1);
            v2 <= v1; first2 <= first1; last2 <= last1; fin2 <= fin1;
            // ---- accumulate / emit (B2A output valid when v2) ----
            if (v2) begin
                if (last2) begin
                    f0 <= (first2 ? {W{1'b0}} : acc0) + term0 + rnd[3*W-1:2*W];
                    f1 <= (first2 ? {W{1'b0}} : acc1) + term1 - rnd[3*W-1:2*W];
                    out_valid <= 1'b1;
                end else begin
                    acc0 <= (first2 ? {W{1'b0}} : acc0) + term0;
                    acc1 <= (first2 ? {W{1'b0}} : acc1) + term1;
                end
                if (fin2) done <= 1'b1;
            end
        end
    end
endmodule
