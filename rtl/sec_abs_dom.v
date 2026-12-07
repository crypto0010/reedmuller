// First-order masked absolute value of a W-bit two's-complement value.
//   sign = MSB ;  negx = (~x)+1 = -x  (sec_add) ;  abs = sign ? negx : x  (sec_mux)
// Two phases: NEGATE (sec_add) then SELECT (sec_mux, 1 cy). start/done handshake.
`timescale 1ns/1ps
module sec_abs_dom #(parameter W = 12) (
    input  wire         clk, rst_n, start,
    input  wire [W-1:0] x0, x1,
    input  wire [1:0]   rnd_add,
    input  wire [W-1:0] rnd_mux,
    output reg          done,
    output wire [W-1:0] ab0, ab1
);
    reg [W-1:0] x0r, x1r;
    reg         neg_start, do_mux;
    reg [1:0]   st;
    localparam IDLE=0, NEG=1, SEL=2;

    // NEGATE: -x = (~x) + 1  ->  sec_add(~x, 0, cin=1)
    wire [W-1:0] nx0 = x0r ^ {W{1'b1}}, nx1 = x1r;
    wire neg_done; wire [W-1:0] neg0, neg1; wire nc0, nc1;
    sec_add_dom #(.W(W)) u_neg (.clk(clk),.rst_n(rst_n),.start(neg_start),
        .a0(nx0),.a1(nx1),.b0({W{1'b0}}),.b1({W{1'b0}}),.cin(1'b1),.rnd(rnd_add),
        .done(neg_done),.s0(neg0),.s1(neg1),.cy0(nc0),.cy1(nc1));

    // SELECT: sign ? neg : x   (sign = MSB shares)
    wire sgn0 = x0r[W-1], sgn1 = x1r[W-1];
    sec_mux_dom #(.W(W)) u_mux (.clk(clk), .c0(sgn0),.c1(sgn1),
        .x0(neg0),.x1(neg1), .y0(x0r),.y1(x1r), .r(rnd_mux), .m0(ab0),.m1(ab1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin st<=IDLE; neg_start<=0; done<=0; x0r<=0; x1r<=0; end
        else begin
            neg_start<=1'b0; done<=1'b0;
            case (st)
                IDLE: if (start) begin x0r<=x0; x1r<=x1; neg_start<=1'b1; st<=NEG; end
                NEG:  if (neg_done) st<=SEL;        // neg0/1 valid; mux is combinational+1cy
                SEL:  begin done<=1'b1; st<=IDLE; end   // mux output valid (1-cy after neg done)
            endcase
        end
    end
endmodule
