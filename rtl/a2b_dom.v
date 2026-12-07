// First-order Arithmetic->Boolean conversion (CGV/Goubin style):
// Boolean-share each arithmetic share (a0 -> (a0^m,m), a1 -> (a1^n,n)) then add
// them in the masked Boolean domain. Output (b0^b1) == (a0+a1) mod 2^W.
// Wraps sec_add_dom. start/done handshake; m_rand,n_rand are fresh W-bit randoms.
`timescale 1ns/1ps
module a2b_dom #(parameter W = 12) (
    input  wire         clk, rst_n, start,
    input  wire [W-1:0] a0, a1,            // arithmetic shares
    input  wire [W-1:0] m_rand, n_rand,    // fresh masks (latched at start)
    input  wire [1:0]   rnd,               // per-cycle randomness for the adder
    output wire         done,
    output wire [W-1:0] b0, b1
);
    reg [W-1:0] A0,A1,B0,B1;
    reg         add_start;
    reg [1:0]   st;
    localparam IDLE=0, RUN=1;
    wire add_done;
    wire [W-1:0] s0,s1; wire cyo0,cyo1;
    sec_add_dom #(.W(W)) u_add (.clk(clk),.rst_n(rst_n),.start(add_start),
        .a0(A0),.a1(A1),.b0(B0),.b1(B1),.cin(1'b0),.rnd(rnd),
        .done(add_done),.s0(s0),.s1(s1),.cy0(cyo0),.cy1(cyo1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin st<=IDLE; add_start<=0; A0<=0;A1<=0;B0<=0;B1<=0; end
        else begin
            add_start<=1'b0;
            case (st)
                IDLE: if (start) begin
                    A0 <= a0 ^ m_rand; A1 <= m_rand;   // bool shares of a0
                    B0 <= a1 ^ n_rand; B1 <= n_rand;   // bool shares of a1
                    add_start <= 1'b1; st<=RUN;
                end
                RUN: if (add_done) st<=IDLE;
            endcase
        end
    end
    assign done = add_done;
    assign b0 = s0; assign b1 = s1;
endmodule
