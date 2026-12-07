// ============================================================================
// First-order masked Boolean adder (bit-serial), glitch-robust via DOM-ANDs.
// Computes s = a + b + cin (mod 2^W) on Boolean shares, plus the carry-out.
//   sum_i   = a_i ^ b_i ^ c_i                         (linear, share-wise)
//   c_{i+1} = (a_i & b_i) ^ (c_i & (a_i ^ b_i))       (two DOM-ANDs)
// LSB->MSB, 2 cycles/bit (drive DOM-ANDs, then combine). `rnd` supplies 2 fresh
// random bits per bit-step. start/done handshake.
// ============================================================================
`timescale 1ns/1ps

module sec_add_dom #(parameter W = 12) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [W-1:0] a0, a1, b0, b1,
    input  wire         cin,            // public carry-in
    input  wire [1:0]   rnd,            // 2 fresh random bits per cycle
    output reg          done,
    output reg  [W-1:0] s0, s1,
    output reg          cy0, cy1        // carry-out shares
);
    reg [W-1:0] a0r,a1r,b0r,b1r;
    reg [4:0]   i;
    localparam S_IDLE=0, S_DRIVE=1, S_COMBINE=2, S_DONE=3;
    reg [1:0] st;

    // current-bit shares
    wire ai0 = a0r[i], ai1 = a1r[i], bi0 = b0r[i], bi1 = b1r[i];
    wire pi0 = ai0 ^ bi0, pi1 = ai1 ^ bi1;     // a^b (propagate)

    // two DOM-ANDs: g = a&b ; cp = c&(a^b)
    wire g0, g1, cp0, cp1;
    sec_and_dom #(.W(1)) u_g  (.clk(clk), .a0(ai0),.a1(ai1),.b0(bi0),.b1(bi1),.r(rnd[0]), .c0(g0),.c1(g1));
    sec_and_dom #(.W(1)) u_cp (.clk(clk), .a0(cy0),.a1(cy1),.b0(pi0),.b1(pi1),.r(rnd[1]), .c0(cp0),.c1(cp1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; done<=0; s0<=0; s1<=0; cy0<=0; cy1<=0; i<=0;
            a0r<=0;a1r<=0;b0r<=0;b1r<=0;
        end else begin
            done<=1'b0;
            case (st)
                S_IDLE: if (start) begin
                    a0r<=a0;a1r<=a1;b0r<=b0;b1r<=b1;
                    cy0<=cin; cy1<=1'b0; i<=0; s0<=0; s1<=0; st<=S_DRIVE;
                end
                S_DRIVE: st<=S_COMBINE;     // DOM-ANDs capture inputs on this edge
                S_COMBINE: begin
                    // sum bit uses the CURRENT carry-in (cy) for bit i
                    s0[i] <= ai0 ^ bi0 ^ cy0;
                    s1[i] <= ai1 ^ bi1 ^ cy1;
                    // next carry from DOM-AND outputs (valid this cycle)
                    cy0 <= g0 ^ cp0;
                    cy1 <= g1 ^ cp1;
                    if (i == W-1) st<=S_DONE;
                    else begin i<=i+5'd1; st<=S_DRIVE; end
                end
                S_DONE: begin done<=1'b1; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
