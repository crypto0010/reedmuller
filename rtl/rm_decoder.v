// ============================================================================
// HQC inner Reed-Muller decoder [128,8,64], duplicated MULT times (HQC-1: 3).
// Combinational reference baseline (Phase 1) -- the block to be masked later.
//
//   ExpandAndSum (F): per position j, sum over MULT copies of (-1)^bit  (linear)
//   FHT            : 128-point Fast Walsh-Hadamard, 7 ± stages           (linear)
//   FindPeaks      : argmax |.|, sign -> 8th bit, tie-break smaller index (nonlinear)
//
// Input  cw : duplicated codeword, bit (c*128 + j) = copy c, position j.
// Output byte_out = {const_bit, location[6:0]} where const_bit = (peak < 0).
// Matches hqc/reedmuller.py exactly.
// ============================================================================
`timescale 1ns/1ps

module rm_decoder #(
    parameter MULT = 3,
    parameter DW   = 12          // signed datapath width (max |.| = 128*MULT)
)(
    input  wire [128*MULT-1:0] cw,
    output reg  [7:0]          byte_out
);
    localparam N = 128;

    // node[0] = ExpandAndSum output; node[1..7] = FHT stages; node[7] = result.
    wire signed [DW-1:0] node [0:7][0:N-1];

    genvar st, j;
    generate
        // ---- Step 1: ExpandAndSum (MULT = 3) ----
        for (j = 0; j < N; j = j + 1) begin : gexp
            assign node[0][j] =
                  (cw[0*N + j] ? -12'sd1 : 12'sd1)
                + (cw[1*N + j] ? -12'sd1 : 12'sd1)
                + (cw[2*N + j] ? -12'sd1 : 12'sd1);
        end
        // ---- Step 2: FHT, 7 stages with stride H = 1,2,4,...,64 ----
        for (st = 0; st < 7; st = st + 1) begin : gstg
            localparam integer H = (1 << st);
            for (j = 0; j < N; j = j + 1) begin : gln
                if ((j & H) == 0)
                    assign node[st+1][j] = node[st][j] + node[st][j ^ H];
                else
                    assign node[st+1][j] = node[st][j ^ H] - node[st][j];
            end
        end
    endgenerate

    // ---- Step 3: FindPeaks (argmax of |.|, strict > keeps smallest index) ----
    function [DW-1:0] aabs(input signed [DW-1:0] x);
        aabs = x[DW-1] ? (-x) : x;
    endfunction

    integer k;
    reg [DW-1:0] best_abs, av;
    reg [6:0]    best_loc;
    reg          best_neg;
    always @(*) begin
        best_abs = aabs(node[7][0]);
        best_loc = 7'd0;
        best_neg = node[7][0][DW-1];
        for (k = 1; k < N; k = k + 1) begin
            av = aabs(node[7][k]);
            if (av > best_abs) begin
                best_abs = av;
                best_loc = k[6:0];
                best_neg = node[7][k][DW-1];
            end
        end
        byte_out = {best_neg, best_loc};
    end
endmodule
