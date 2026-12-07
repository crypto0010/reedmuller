// ============================================================================
// On-silicon randomized noisy-codeword self-test, masked decoder rev. 2.
// Runs the masked decoder DIRECTLY on the 100 MHz
// board clock (no divider).
//
// Endless loop:
//  1. GEN (384 cy): message mu = running 8-bit counter (all 256 messages
//     cyclically); each of the 384 duplicated-RM bits is flipped with
//     probability p in {8,24,48,64}/256 (expected weight 12/36/72/96, chosen
//     per vector), giving light, moderate, heavy and beyond-radius noise.
//     A uniform Boolean mask splits the noisy word into shares (cw0, cw1).
//  2. DEC: masked_rm_decoder_v2(cw0,cw1) and the unmasked rm_decoder_stream
//     (noisy word) decode concurrently. Masking randomness: independent
//     64-bit xorshift stream, fresh every cycle.
//  3. CHECK: weight <= 95 -> masked output must equal mu (and so must the
//     reference); always -> masked output must equal the reference output.
// Counters are read over JTAG (VIO):
//   p0 total vectors      p1 vectors with weight <= 95
//   p2 masked != mu (w<=95)   p3 masked != unmasked reference (all)
//   p4 beyond-radius vectors decoded to a byte != mu (heavy-noise exercised)
//   p5 {max weight, min weight}   p6 reference != mu (w<=95)
// ============================================================================
`timescale 1ns/1ps
module mdec_v2_selftest_top (
    input  wire       clk,          // 100 MHz
    input  wire       rst_n,
    output reg  [3:0] led
);
    localparam N = 384;
    // ---------------- PRNGs (xorshift64) ----------------
    reg [63:0] pa, pr;
    wire [63:0] pa1 = pa ^ (pa << 13);
    wire [63:0] pa2 = pa1 ^ (pa1 >> 7);
    wire [63:0] pa_n = pa2 ^ (pa2 << 17);
    wire [63:0] pr1 = pr ^ (pr << 13);
    wire [63:0] pr2 = pr1 ^ (pr1 >> 7);
    wire [63:0] pr_n = pr2 ^ (pr2 << 17);
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin pa <= 64'h9E37_79B9_7F4A_7C15; pr <= 64'hD1B5_4A32_D192_ED03; end
        else begin pa <= pa_n; pr <= pr_n; end

    // ---------------- vector generator ----------------
    reg [N-1:0] cw0, cw1, cwp;
    reg [7:0]   mu;
    reg [1:0]   lvl;
    reg [8:0]   k, weight;
    wire [7:0]  thr = (lvl == 2'd0) ? 8'd8 : (lvl == 2'd1) ? 8'd24 : (lvl == 2'd2) ? 8'd48 : 8'd64;
    wire        base = mu[7] ^ (^(mu[6:0] & k[6:0]));
    wire        e    = (pa[7:0] < thr);
    wire        bitv = base ^ e;
    wire        msk  = pa[8];

    // ---------------- decoders ----------------
    reg  dstart;
    wire mdone, rdone, rbusy;
    wire [7:0] mb0, mb1, rbyte;
    masked_rm_decoder_v2 #(.MULT(3), .W(12)) u_mdec (.clk(clk), .rst_n(rst_n),
        .start(dstart), .cw0(cw0), .cw1(cw1), .rnd_in(pr), .done(mdone),
        .byte0(mb0), .byte1(mb1));
    rm_decoder_stream #(.MULT(3)) u_ref (.clk(clk), .rst_n(rst_n), .start(dstart),
        .cw(cwp), .busy(rbusy), .done(rdone), .byte_out(rbyte));

    // ---------------- control / checking ----------------
    localparam S_GEN=0, S_START=1, S_WAIT=2, S_CHECK=3;
    reg [1:0]  st;
    reg        mgot, rgot;
    reg [7:0]  mres, rres;
    reg [31:0] n_total, n_in, n_mis_truth, n_mis_ref, n_beyond_diff, n_ref_truth;
    reg [8:0]  wmin, wmax;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_GEN; k<=0; weight<=0; mu<=0; lvl<=0; dstart<=0; mgot<=0; rgot<=0;
            mres<=0; rres<=0; n_total<=0; n_in<=0; n_mis_truth<=0; n_mis_ref<=0;
            n_beyond_diff<=0; n_ref_truth<=0; wmin<=9'h1FF; wmax<=0;
            cw0<=0; cw1<=0; cwp<=0;
        end else begin
            dstart <= 1'b0;
            case (st)
                S_GEN: begin
                    cwp <= {bitv, cwp[N-1:1]};          // position k enters at the top,
                    cw0 <= {bitv ^ msk, cw0[N-1:1]};    // after 384 shifts bit k sits
                    cw1 <= {msk, cw1[N-1:1]};           // at index k
                    weight <= weight + {8'd0, e};
                    if (k == N-1) begin k <= 0; st <= S_START; end
                    else k <= k + 9'd1;
                end
                S_START: begin dstart <= 1'b1; mgot <= 0; rgot <= 0; st <= S_WAIT; end
                S_WAIT: begin
                    if (mdone) begin mgot <= 1'b1; mres <= mb0 ^ mb1; end
                    if (rdone) begin rgot <= 1'b1; rres <= rbyte; end
                    if (mgot && rgot) st <= S_CHECK;
                end
                S_CHECK: begin
                    n_total <= n_total + 1;
                    if (weight < wmin) wmin <= weight;
                    if (weight > wmax) wmax <= weight;
                    if (weight <= 9'd95) begin
                        n_in <= n_in + 1;
                        if (mres != mu) n_mis_truth <= n_mis_truth + 1;
                        if (rres != mu) n_ref_truth <= n_ref_truth + 1;
                    end else if (mres != mu) n_beyond_diff <= n_beyond_diff + 1;
                    if (mres != rres) n_mis_ref <= n_mis_ref + 1;
                    mu <= mu + 8'd1;
                    lvl <= pa[17:16];
                    weight <= 0;
                    st <= S_GEN;
                end
            endcase
        end
    end

    reg [26:0] hb; always @(posedge clk) hb <= hb + 27'd1;
    always @(posedge clk) begin
        led[0] <= (n_total != 0) && (n_mis_truth == 0) && (n_mis_ref == 0);
        led[1] <= (n_mis_truth != 0) || (n_mis_ref != 0);
        led[2] <= hb[26];
        led[3] <= n_total[12];
    end

`ifndef NO_VIO
    vio_st u_vio (.clk(clk), .probe_in0(n_total), .probe_in1(n_in),
        .probe_in2(n_mis_truth), .probe_in3(n_mis_ref), .probe_in4(n_beyond_diff),
        .probe_in5({7'd0, wmax, 7'd0, wmin}), .probe_in6(n_ref_truth));
`endif
endmodule
