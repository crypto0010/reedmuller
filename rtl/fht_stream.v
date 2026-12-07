// ============================================================================
// Streaming 128-point Fast Hadamard Transform (Green machine), revision 2.
//
// Storage is two shift registers WITHOUT reset, so Vivado maps them to SRL
// (SRLC32E) primitives instead of flip-flops + wide read multiplexers:
//   q : 128-deep FIFO (push = shift in at q[0], read = q[cnt-1] dynamic tap)
//   d : 64-deep delay line of the single-path-delay-feedback (SDF) butterfly,
//       tapped at d[s-1], s = 2^pass.
// One radix-2 butterfly is reused for the 7 passes; pass p streams the 128
// values out of q, through the SDF stage of stride s, and back into q in
// natural order, taking 128+s cycles (1,023 cycles for all seven passes).
//
// The engine is domain-agnostic: in the masked decoder ONE INSTANCE PER SHARE
// is used, so no register, delay-line cell or read multiplexer ever holds or
// combines values of both shares (domain separation by construction).
//
// Interface: push values with in_valid/in_data while idle (load), pulse start,
// wait for done, then read out_data (head) and pulse out_pop for the next one.
// Arithmetic is modulo 2^W (two's complement), as required for arithmetic
// shares; for unmasked values |W[k]| <= 128*mult fits in W = 12 bits.
// ============================================================================
`timescale 1ns/1ps

module fht_stream #(parameter W = 12) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         in_valid,
    input  wire [W-1:0] in_data,
    input  wire         start,
    output reg          busy,
    output reg          done,
    input  wire         out_pop,
    output wire [W-1:0] out_data
);
    // ---------------- storage (no reset -> SRL inference) ----------------
    reg [W-1:0] q [0:127];
    reg [W-1:0] d [0:63];

    reg  [7:0] cnt;                       // number of valid entries in q
    wire [6:0] ra   = cnt[6:0] - 7'd1;    // head (oldest) = q[cnt-1]
    wire [W-1:0] qhead = q[ra];
    assign out_data = qhead;

    reg  [2:0] pass;
    reg  [7:0] n;                         // cycle within the pass, 0..127+s
    wire [6:0] s     = 7'd1 << pass;      // butterfly stride
    wire [5:0] da    = s[5:0] - 6'd1;     // delay-line tap = s-1  (s<=64)
    wire [W-1:0] dtap = d[da];

    // SDF butterfly: first half of each 2s-block -> delay x, emit pending (a-b);
    // second half -> emit a+b, delay a-b.  For n>=128 (flush) n[6:0]<s, so
    // `second` is 0 and the pending (a-b) values drain from the delay line.
    wire second  = |(n[6:0] & s);
    wire [W-1:0] bfly_out  = second ? (dtap + qhead) : dtap;
    wire [W-1:0] bfly_dly  = second ? (dtap - qhead) : qhead;

    wire run_pop  = busy & ~n[7];                 // consume while n < 128
    wire run_push = busy & (n >= {1'b0, s});      // produce after latency s
    wire push     = busy ? run_push : in_valid;
    wire [W-1:0] push_data = busy ? bfly_out : in_data;
    wire pop      = busy ? run_pop : out_pop;

    integer i;
    always @(posedge clk) begin
        if (push) begin
            q[0] <= push_data;
            for (i = 1; i < 128; i = i + 1) q[i] <= q[i-1];
        end
        if (busy) begin
            d[0] <= bfly_dly;
            for (i = 1; i < 64; i = i + 1) d[i] <= d[i-1];
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= 8'd0; busy <= 1'b0; done <= 1'b0; pass <= 3'd0; n <= 8'd0;
        end else begin
            done <= 1'b0;
            cnt  <= cnt + {7'd0, push} - {7'd0, pop};
            if (!busy) begin
                if (start) begin busy <= 1'b1; pass <= 3'd0; n <= 8'd0; end
            end else begin
                if (n == 8'd127 + {1'b0, s}) begin
                    n <= 8'd0;
                    if (pass == 3'd6) begin busy <= 1'b0; done <= 1'b1; end
                    else pass <= pass + 3'd1;
                end else n <= n + 8'd1;
            end
        end
    end
endmodule
