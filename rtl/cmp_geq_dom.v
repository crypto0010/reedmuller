// First-order masked unsigned compare: g = (a >= b), 1-bit Boolean-shared.
// a >= b  <=>  carry-out of (a + ~b + 1).  Wraps sec_add_dom (carry).
// sec_gt(a,b) is composed by the caller: gt(a,b) = NOT geq(b,a).
`timescale 1ns/1ps
module cmp_geq_dom #(parameter W = 12) (
    input  wire         clk, rst_n, start,
    input  wire [W-1:0] a0, a1, b0, b1,
    input  wire [1:0]   rnd,
    output wire         done,
    output wire         g0, g1            // 1-bit shares of (a >= b)
);
    reg [W-1:0] a0r,a1r,b0r,b1r;
    reg         add_start;
    reg [1:0]   st;
    localparam IDLE=0, RUN=1;
    wire [W-1:0] nb0 = b0r ^ {W{1'b1}}, nb1 = b1r;    // ~b on one share
    wire add_done; wire [W-1:0] s0,s1; wire cy0,cy1;
    sec_add_dom #(.W(W)) u_add (.clk(clk),.rst_n(rst_n),.start(add_start),
        .a0(a0r),.a1(a1r),.b0(nb0),.b1(nb1),.cin(1'b1),.rnd(rnd),
        .done(add_done),.s0(s0),.s1(s1),.cy0(cy0),.cy1(cy1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin st<=IDLE; add_start<=0; a0r<=0;a1r<=0;b0r<=0;b1r<=0; end
        else begin
            add_start<=1'b0;
            case (st)
                IDLE: if (start) begin a0r<=a0;a1r<=a1;b0r<=b0;b1r<=b1; add_start<=1'b1; st<=RUN; end
                RUN: if (add_done) st<=IDLE;
            endcase
        end
    end
    assign done = add_done;
    assign g0 = cy0; assign g1 = cy1;
endmodule
