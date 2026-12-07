// ============================================================================
// HQC Reed-Muller decoder [128,8,64] x MULT -- FOLDED STREAMING variant (rev. 2)
//
//   EXPAND : 128 cy   F[j] = sum_c (-1)^cw[c*128+j], streamed into the FHT FIFO
//   FHT    : 1,023 cy (fht_stream: one SDF butterfly, SRL storage, 7 passes)
//   PEAK   : 128 cy + 1  running argmax over the FIFO output (strict >, so the
//            smallest index wins ties -- identical to hqc/reedmuller.py)
// This is the unmasked twin of the revision-2 masked decoder: same FHT engine,
// same streaming order, so masked-vs-unmasked overheads are like-for-like.
// ============================================================================
`timescale 1ns/1ps

module rm_decoder_stream #(
    parameter MULT = 3,
    parameter DW   = 12
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 start,
    input  wire [128*MULT-1:0]  cw,
    output reg                  busy,
    output reg                  done,
    output reg  [7:0]           byte_out
);
    localparam N = 128;
    localparam S_IDLE=0, S_EXP=1, S_FHT=2, S_FHTW=3, S_PEAK=4, S_LAST=5, S_DONE=6;
    reg [2:0] st;
    reg [7:0] j;

    // ExpandAndSum of position j (sum of MULT terms +/-1)
    integer c;
    reg signed [DW-1:0] fval;
    always @(*) begin
        fval = {DW{1'b0}};
        for (c = 0; c < MULT; c = c + 1)
            fval = fval + (cw[c*N + j[6:0]] ? -12'sd1 : 12'sd1);
    end

    reg  fht_start;
    wire fht_busy, fht_done;
    wire [DW-1:0] w_head;
    wire peak_pop = (st == S_PEAK);
    fht_stream #(.W(DW)) u_fht (.clk(clk), .rst_n(rst_n),
        .in_valid(st == S_EXP), .in_data(fval),
        .start(fht_start), .busy(fht_busy), .done(fht_done),
        .out_pop(peak_pop), .out_data(w_head));

    // one-stage pipeline in front of the comparator
    reg signed [DW-1:0] wv;
    reg [6:0]  wv_idx;
    reg        wv_valid;
    wire [DW-1:0] wabs = wv[DW-1] ? (-wv) : wv;
    reg [DW-1:0] best_abs;
    reg [6:0]    best_loc;
    reg          best_neg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; busy<=0; done<=0; byte_out<=0; j<=0; fht_start<=0;
            wv<=0; wv_idx<=0; wv_valid<=0; best_abs<=0; best_loc<=0; best_neg<=0;
        end else begin
            done<=1'b0; fht_start<=1'b0;
            // comparator stage (strict > keeps the smallest index on ties)
            wv_valid <= peak_pop;
            if (peak_pop) begin wv <= w_head; wv_idx <= j[6:0]; end
            if (wv_valid) begin
                if (wv_idx == 7'd0 || wabs > best_abs) begin
                    best_abs <= wabs; best_loc <= wv_idx; best_neg <= wv[DW-1];
                end
            end
            case (st)
                S_IDLE: if (start) begin busy<=1'b1; j<=0; st<=S_EXP; end
                S_EXP:  if (j == 8'd127) begin j<=0; fht_start<=1'b1; st<=S_FHTW; end
                        else j <= j + 8'd1;
                S_FHTW: if (fht_done) begin j<=0; st<=S_PEAK; end
                S_PEAK: if (j == 8'd127) st<=S_LAST; else j <= j + 8'd1;
                S_LAST: st<=S_DONE;                       // last compare lands
                S_DONE: begin byte_out <= {best_neg, best_loc}; done<=1'b1;
                              busy<=1'b0; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
