// ============================================================================
// HQC Reed-Muller decoder [128,8,64] x MULT -- FOLDED / sequential (Phase 2.1).
//
// Same function as rm_decoder.v but area-efficient: one 128xDW scratchpad and
// one reused butterfly, so it fits with headroom to add masking shares later.
//   EXPAND : 128 cycles, mem[j] = sum_c (-1)^bit  (ExpandAndSum, linear)
//   FHT    : 7 passes x 64 in-place butterflies (a,b)->(a+b,a-b)  (linear)
//   PEAK   : 128-cycle running argmax |.| -> {sign, location}     (nonlinear)
// Handshake: pulse `start`; `done` pulses when `byte_out` is valid.
// Matches hqc/reedmuller.py exactly.
// ============================================================================
`timescale 1ns/1ps

module rm_decoder_folded #(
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

    // Register-file scratchpad: the in-place butterfly needs 2 reads + 2 writes
    // per cycle, so a register array (combinational reads) is used rather than a
    // single-write-port RAM. 128xDW is small; a 2-cycle BRAM variant is a later
    // area optimization.
    reg signed [DW-1:0] mem [0:N-1];

    localparam S_IDLE=0, S_EXPAND=1, S_FHT=2, S_PEAK=3, S_DONE=4;
    reg [2:0]  st;
    reg [7:0]  jc;         // generic position counter (0..127)
    reg [2:0]  pass;       // FHT pass 0..6
    reg [6:0]  bcnt;       // butterfly counter 0..63

    // ExpandAndSum for current position jc (combinational, MULT=3)
    wire signed [DW-1:0] fval =
          (cw[0*N + jc] ? -12'sd1 : 12'sd1)
        + (cw[1*N + jc] ? -12'sd1 : 12'sd1)
        + (cw[2*N + jc] ? -12'sd1 : 12'sd1);

    // FHT butterfly index generation: insert a 0 at bit `pass` of bcnt -> low j
    wire [6:0] lowmask = (7'd1 << pass) - 7'd1;
    wire [7:0] jlo = ({1'b0, (bcnt & ~lowmask)} << 1) | (bcnt & lowmask);
    wire [7:0] jhi = jlo | (8'd1 << pass);
    wire signed [DW-1:0] a = mem[jlo];
    wire signed [DW-1:0] b = mem[jhi];

    // running argmax state
    reg [DW-1:0] best_abs;
    reg [6:0]    best_loc;
    reg          best_neg;
    wire signed [DW-1:0] pv = mem[jc];
    wire [DW-1:0] pabs = pv[DW-1] ? (-pv) : pv;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= S_IDLE; busy <= 1'b0; done <= 1'b0; byte_out <= 8'd0;
            jc <= 8'd0; pass <= 3'd0; bcnt <= 7'd0;
            best_abs <= {DW{1'b0}}; best_loc <= 7'd0; best_neg <= 1'b0;
        end else begin
            done <= 1'b0;
            case (st)
                S_IDLE: if (start) begin
                    busy <= 1'b1; jc <= 8'd0; st <= S_EXPAND;
                end
                S_EXPAND: begin
                    mem[jc] <= fval;
                    if (jc == 8'd127) begin jc <= 8'd0; pass <= 3'd0; bcnt <= 7'd0; st <= S_FHT; end
                    else jc <= jc + 8'd1;
                end
                S_FHT: begin
                    // in-place butterfly (reads see old values; writes are NBA)
                    mem[jlo] <= a + b;
                    mem[jhi] <= a - b;
                    if (bcnt == 7'd63) begin
                        bcnt <= 7'd0;
                        if (pass == 3'd6) begin
                            jc <= 8'd0;
                            best_abs <= {DW{1'b0}};   // <= |mem[0]| handled at first PEAK step
                            st <= S_PEAK;
                        end else pass <= pass + 3'd1;
                    end else bcnt <= bcnt + 7'd1;
                end
                S_PEAK: begin
                    // running argmax with strict > (keeps smallest index on ties)
                    if (jc == 8'd0) begin
                        best_abs <= pabs; best_loc <= 7'd0; best_neg <= pv[DW-1];
                    end else if (pabs > best_abs) begin
                        best_abs <= pabs; best_loc <= jc[6:0]; best_neg <= pv[DW-1];
                    end
                    if (jc == 8'd127) st <= S_DONE;
                    else jc <= jc + 8'd1;
                end
                S_DONE: begin
                    byte_out <= {best_neg, best_loc};
                    done <= 1'b1; busy <= 1'b0; st <= S_IDLE;
                end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
