// ============================================================================
// First-order masked absolute value, revision 2.
//   sign = MSB ; negx = (~x)+1 (sec_add) ; abs = sign ? negx : x (sec_mux)
// Fix over rev. 1: the select condition is the MSB of the SAME sharing that
// feeds the multiplexer data inputs (x ^ negx). Using the raw MSB shares makes
// the DOM cross-domain product (c0 & t1) see x0[W-1] and x1[W-1] in one
// glitch-extended cone, revealing the sign. Here the condition is re-shared
// with a fresh bit s and registered first:  c0 = x0[W-1]^s,  c1 = x1[W-1]^s.
// The refresh happens in the same cycle the operands are latched, so the
// latency (28 cycles) is unchanged; it costs one extra random bit.
// ============================================================================
`timescale 1ns/1ps
module sec_abs_dom_v2 #(parameter W = 12) (
    input  wire         clk, rst_n, start,
    input  wire [W-1:0] x0, x1,
    input  wire [1:0]   rnd_add,
    input  wire [W-1:0] rnd_mux,
    input  wire         rnd_sgn,        // fresh bit for the condition refresh
    output reg          done,
    output wire [W-1:0] ab0, ab1
);
    reg [W-1:0] x0r, x1r;
    reg         sg0, sg1;               // refreshed sign shares
    reg         neg_start;
    reg [1:0]   st;
    localparam IDLE=0, NEG=1, SEL=2;

    wire [W-1:0] nx0 = x0r ^ {W{1'b1}}, nx1 = x1r;
    wire neg_done; wire [W-1:0] neg0, neg1; wire nc0, nc1;
    sec_add_dom #(.W(W)) u_neg (.clk(clk),.rst_n(rst_n),.start(neg_start),
        .a0(nx0),.a1(nx1),.b0({W{1'b0}}),.b1({W{1'b0}}),.cin(1'b1),.rnd(rnd_add),
        .done(neg_done),.s0(neg0),.s1(neg1),.cy0(nc0),.cy1(nc1));

    sec_mux_dom #(.W(W)) u_mux (.clk(clk), .c0(sg0),.c1(sg1),
        .x0(neg0),.x1(neg1), .y0(x0r),.y1(x1r), .r(rnd_mux), .m0(ab0),.m1(ab1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin st<=IDLE; neg_start<=0; done<=0; x0r<=0; x1r<=0; sg0<=0; sg1<=0; end
        else begin
            neg_start<=1'b0; done<=1'b0;
            case (st)
                IDLE: if (start) begin
                    x0r<=x0; x1r<=x1;
                    sg0<=x0[W-1]^rnd_sgn;  sg1<=x1[W-1]^rnd_sgn;
                    neg_start<=1'b1; st<=NEG;
                end
                NEG:  if (neg_done) st<=SEL;
                SEL:  begin done<=1'b1; st<=IDLE; end
            endcase
        end
    end
endmodule
