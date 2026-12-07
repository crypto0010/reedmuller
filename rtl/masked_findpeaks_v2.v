// ============================================================================
// Masked FindPeaks / argmax, revision 2.
// Input : the two FHT output streams (one engine per share): wsh0_in / wsh1_in
//         are the current heads; `pop` advances both streams by one.
// Output: two Boolean shares of the decoded byte {sign, location}.
// Per coefficient j:  A2B(W[j]) -> sec_abs -> (j>0) gt = NOT geq(best,|W[j]|)
//   -> three masked MUXes update {best_abs, best_loc, best_sign}.
// Changes over rev. 1: streaming input (no 128-entry share memories and no
// wide read multiplexers), sec_abs_dom_v2 (refreshed select), the location MUX
// is 7 bits wide, and every gadget draws from a DISJOINT slice of rnd_in
// (rev. 1 reused rnd_in[53:52] and rnd_in[40] across gadgets in one cycle).
// Randomness map (fresh every cycle):
//   [11:0] A2B mask m   [23:12] A2B mask n   [25:24] A2B adder
//   [27:26] abs adder   [39:28] abs MUX      [40]    abs select refresh
//   [42:41] compare     [54:43] |.| MUX      [61:55] location MUX  [62] sign MUX
// ============================================================================
`timescale 1ns/1ps

module masked_findpeaks_v2 #(parameter W = 12) (
    input  wire         clk, rst_n, start,
    output wire         pop,
    input  wire [W-1:0] wsh0_in, wsh1_in,     // arithmetic shares of W[j]
    input  wire [63:0]  rnd_in,
    output reg          done,
    output reg  [7:0]   byte0, byte1
);
    reg  a2b_start, abs_start, cmp_start;
    wire a2b_done, abs_done, cmp_done;
    wire [W-1:0] wb0, wb1, ab0, ab1;
    wire cg0, cg1;
    assign pop = a2b_start;                   // A2B latches the head this cycle

    a2b_dom #(.W(W)) u_a2b (.clk(clk),.rst_n(rst_n),.start(a2b_start),
        .a0(wsh0_in),.a1(wsh1_in),.m_rand(rnd_in[11:0]),.n_rand(rnd_in[23:12]),
        .rnd(rnd_in[25:24]),.done(a2b_done),.b0(wb0),.b1(wb1));

    reg [W-1:0] wb0r, wb1r;
    sec_abs_dom_v2 #(.W(W)) u_abs (.clk(clk),.rst_n(rst_n),.start(abs_start),
        .x0(wb0r),.x1(wb1r),.rnd_add(rnd_in[27:26]),.rnd_mux(rnd_in[39:28]),
        .rnd_sgn(rnd_in[40]),.done(abs_done),.ab0(ab0),.ab1(ab1));

    reg [W-1:0] abs0r, abs1r;
    reg [W-1:0] best_abs0, best_abs1;
    cmp_geq_dom #(.W(W)) u_cmp (.clk(clk),.rst_n(rst_n),.start(cmp_start),
        .a0(best_abs0),.a1(best_abs1),.b0(abs0r),.b1(abs1r),
        .rnd(rnd_in[42:41]),.done(cmp_done),.g0(cg0),.g1(cg1));

    reg gt0, gt1;
    reg [6:0] best_loc0, best_loc1;
    reg [6:0] jloc;                            // public coefficient index
    reg sb0r, sb1r, bsgn0, bsgn1;

    wire [W-1:0] mxa0, mxa1;
    wire [6:0]   mxl0, mxl1;
    wire         mxs0, mxs1;
    sec_mux_dom #(.W(W)) u_mx_abs (.clk(clk),.c0(gt0),.c1(gt1),
        .x0(abs0r),.x1(abs1r),.y0(best_abs0),.y1(best_abs1),.r(rnd_in[54:43]),.m0(mxa0),.m1(mxa1));
    sec_mux_dom #(.W(7)) u_mx_loc (.clk(clk),.c0(gt0),.c1(gt1),
        .x0(jloc),.x1(7'd0),.y0(best_loc0),.y1(best_loc1),.r(rnd_in[61:55]),.m0(mxl0),.m1(mxl1));
    sec_mux_dom #(.W(1)) u_mx_sgn (.clk(clk),.c0(gt0),.c1(gt1),
        .x0(sb0r),.x1(sb1r),.y0(bsgn0),.y1(bsgn1),.r(rnd_in[62]),.m0(mxs0),.m1(mxs1));

    localparam S_IDLE=0,S_A2BG=1,S_A2BW=2,S_ABSG=3,S_ABSW=4,S_UPD=5,
               S_CMPG=6,S_CMPW=7,S_MUX=8,S_MUXL=9,S_DONE=10;
    reg [3:0] st;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; done<=0; jloc<=0; a2b_start<=0; abs_start<=0; cmp_start<=0;
            best_abs0<=0;best_abs1<=0;best_loc0<=0;best_loc1<=0;bsgn0<=0;bsgn1<=0;
            byte0<=0; byte1<=0; gt0<=0; gt1<=0; wb0r<=0; wb1r<=0; abs0r<=0; abs1r<=0;
            sb0r<=0; sb1r<=0;
        end else begin
            done<=0; a2b_start<=0; abs_start<=0; cmp_start<=0;
            case (st)
                S_IDLE: if (start) begin jloc<=0; st<=S_A2BG; end
                S_A2BG: begin a2b_start<=1'b1; st<=S_A2BW; end
                S_A2BW: if (a2b_done) begin
                    wb0r<=wb0; wb1r<=wb1; sb0r<=wb0[W-1]; sb1r<=wb1[W-1]; st<=S_ABSG;
                end
                S_ABSG: begin abs_start<=1'b1; st<=S_ABSW; end
                S_ABSW: if (abs_done) begin abs0r<=ab0; abs1r<=ab1; st<=S_UPD; end
                S_UPD: begin
                    if (jloc==7'd0) begin
                        best_abs0<=abs0r; best_abs1<=abs1r;
                        best_loc0<=7'd0;  best_loc1<=7'd0;
                        bsgn0<=sb0r; bsgn1<=sb1r;
                        jloc<=7'd1; st<=S_A2BG;
                    end else st<=S_CMPG;
                end
                S_CMPG: begin cmp_start<=1'b1; st<=S_CMPW; end
                S_CMPW: if (cmp_done) begin gt0<=cg0 ^ 1'b1; gt1<=cg1; st<=S_MUX; end
                S_MUX:  st<=S_MUXL;
                S_MUXL: begin
                    best_abs0<=mxa0; best_abs1<=mxa1;
                    best_loc0<=mxl0; best_loc1<=mxl1;
                    bsgn0<=mxs0; bsgn1<=mxs1;
                    if (jloc==7'd127) st<=S_DONE;
                    else begin jloc<=jloc+7'd1; st<=S_A2BG; end
                end
                S_DONE: begin
                    byte0<={bsgn0, best_loc0};
                    byte1<={bsgn1, best_loc1};
                    done<=1'b1; st<=S_IDLE;
                end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
