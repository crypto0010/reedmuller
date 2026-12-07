// Masked ExpandAndSum (Phase 2b linear stage). Input: duplicated codeword as 2
// Boolean shares (cw0, cw1), 128*MULT bits. Output: 128 arithmetic-share pairs
// (F0[j],F1[j]) with (F0[j]+F1[j]) mod 2^W == sum_c (-1)^bit  = ExpandAndSum[j].
// Per position: B2A each of the MULT copy-bits, accumulate (1-2A)/(-2r), then a
// full-width arithmetic REFRESH (uniform shares). Reuses one b2a_dom.
// F shares are written to internal memories, read out via faddr->(f0_out,f1_out).
`timescale 1ns/1ps

module masked_expand #(parameter MULT = 3, parameter W = 12) (
    input  wire                 clk, rst_n, start,
    input  wire [128*MULT-1:0]  cw0, cw1,
    input  wire [W-1:0]         rnd_gamma,   // fresh B2A random each cycle
    input  wire [W-1:0]         rnd_refresh, // fresh refresh random
    output reg                  done,
    input  wire [6:0]           faddr,
    output wire [W-1:0]         f0_out, f1_out
);
    localparam N = 128;
    localparam [W-1:0] MASK = {W{1'b1}};

    reg [W-1:0] F0 [0:N-1];
    reg [W-1:0] F1 [0:N-1];
    assign f0_out = F0[faddr];
    assign f1_out = F1[faddr];

    reg [6:0] j;
    reg [1:0] c;
    reg [W-1:0] acc0, acc1;

    // current copy-bit shares
    wire xb0 = cw0[c*N + j];
    wire xb1 = cw1[c*N + j];
    wire [W-1:0] A0, A1;
    b2a_dom #(.W(W)) u_b2a (.clk(clk), .x0({{(W-1){1'b0}},xb0}), .x1({{(W-1){1'b0}},xb1}),
                            .gamma(rnd_gamma), .a0(A0), .a1(A1));

    localparam S_IDLE=0, S_BGO=1, S_BRD=2, S_REF=3, S_DONE=4;
    reg [2:0] st;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; done<=0; j<=0; c<=0; acc0<=0; acc1<=0;
        end else begin
            done<=1'b0;
            case (st)
                S_IDLE: if (start) begin j<=0; c<=0; acc0<=0; acc1<=0; st<=S_BGO; end
                S_BGO:  st<=S_BRD;                       // b2a captures this edge
                S_BRD:  begin                            // A0,A1 valid
                    acc0 <= (acc0 + 1 - {A0[W-2:0],1'b0}) & MASK;       // += 1 - 2*A0
                    acc1 <= (acc1 - {A1[W-2:0],1'b0}) & MASK;           // += -2*A1
                    if (c == MULT-1) st<=S_REF;
                    else begin c<=c+2'd1; st<=S_BGO; end
                end
                S_REF: begin                             // refresh + store
                    F0[j] <= (acc0 + rnd_refresh) & MASK;
                    F1[j] <= (acc1 - rnd_refresh) & MASK;
                    if (j == N-1) st<=S_DONE;
                    else begin j<=j+7'd1; c<=0; acc0<=0; acc1<=0; st<=S_BGO; end
                end
                S_DONE: begin done<=1'b1; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
