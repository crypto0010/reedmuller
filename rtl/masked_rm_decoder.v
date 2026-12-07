// ============================================================================
// FULL first-order masked HQC Reed-Muller decoder (Phase 2b top).
//   cw (2 Boolean shares) -> masked_expand -> F0,F1 (arith shares)
//   F0 -> fht_engine -> W0 ;  F1 -> fht_engine -> W1   (linear, per share)
//   (W0,W1) -> masked_findpeaks -> 2 Boolean shares of the decoded byte
// Secret is never recombined. `rnd_in` must be fresh every cycle.
// Memory-interface signals are combinational (aligned with combinational reads);
// only state, counters and start pulses are registered.
// ============================================================================
`timescale 1ns/1ps

module masked_rm_decoder #(parameter MULT = 3, parameter W = 12) (
    input  wire                 clk, rst_n, start,
    input  wire [128*MULT-1:0]  cw0, cw1,
    input  wire [63:0]          rnd_in,
    output reg                  done,
    output wire [7:0]           byte0, byte1
);
    localparam N = 128;
    localparam S_IDLE=0,S_EXP=1,S_EXPW=2,
               S_LD0=3,S_RUN0=4,S_RUN0W=5,S_ST0=6,
               S_LD1=7,S_RUN1=8,S_RUN1W=9,S_ST1=10,
               S_FP=11,S_FPW=12,S_DONE=13;
    reg [3:0] st;
    reg [7:0] k;
    reg exp_start, fht_start, fp_start;

    // ---- masked ExpandAndSum ----
    wire exp_done;
    wire [6:0] exp_faddr = k[6:0];
    wire [W-1:0] f0_out, f1_out;
    masked_expand #(.MULT(MULT),.W(W)) u_exp (.clk(clk),.rst_n(rst_n),.start(exp_start),
        .cw0(cw0),.cw1(cw1),.rnd_gamma(rnd_in[11:0]),.rnd_refresh(rnd_in[23:12]),
        .done(exp_done),.faddr(exp_faddr),.f0_out(f0_out),.f1_out(f1_out));

    // ---- FHT engine (combinational interface) ----
    wire fht_busy, fht_done;
    wire [W-1:0] fht_rdata;
    reg  [6:0]  fht_waddr, fht_raddr;
    reg  [W-1:0] fht_wdata;
    reg  fht_we;
    always @(*) begin
        fht_waddr = k[6:0]; fht_raddr = k[6:0]; fht_we = 1'b0;
        fht_wdata = f0_out;
        case (st)
            S_LD0: begin fht_we = 1'b1; fht_wdata = f0_out; end
            S_LD1: begin fht_we = 1'b1; fht_wdata = f1_out; end
            default: ;
        endcase
    end
    fht_engine #(.W(W),.N(N)) u_fht (.clk(clk),.rst_n(rst_n),
        .wr_addr(fht_waddr),.wr_data(fht_wdata),.wr_en(fht_we),
        .start(fht_start),.busy(fht_busy),.done(fht_done),
        .rd_addr(fht_raddr),.rd_data(fht_rdata));

    // ---- W share memories + masked FindPeaks ----
    reg [W-1:0] W0mem [0:N-1];
    reg [W-1:0] W1mem [0:N-1];
    wire fp_done;
    wire [6:0] fp_widx;
    masked_findpeaks #(.W(W)) u_fp (.clk(clk),.rst_n(rst_n),.start(fp_start),
        .widx(fp_widx),.wsh0_in(W0mem[fp_widx]),.wsh1_in(W1mem[fp_widx]),
        .rnd_in(rnd_in),.done(fp_done),.byte0(byte0),.byte1(byte1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; done<=0; k<=0; exp_start<=0; fht_start<=0; fp_start<=0;
        end else begin
            done<=0; exp_start<=0; fht_start<=0; fp_start<=0;
            case (st)
                S_IDLE: if (start) begin exp_start<=1'b1; st<=S_EXP; end
                S_EXP:  st<=S_EXPW;
                S_EXPW: if (exp_done) begin k<=0; st<=S_LD0; end
                S_LD0:  if (k==8'd127) begin k<=0; st<=S_RUN0; end else k<=k+8'd1;
                S_RUN0:  begin fht_start<=1'b1; st<=S_RUN0W; end
                S_RUN0W: if (fht_done) begin k<=0; st<=S_ST0; end
                S_ST0: begin
                    W0mem[k[6:0]] <= fht_rdata;
                    if (k==8'd127) begin k<=0; st<=S_LD1; end else k<=k+8'd1;
                end
                S_LD1:  if (k==8'd127) begin k<=0; st<=S_RUN1; end else k<=k+8'd1;
                S_RUN1:  begin fht_start<=1'b1; st<=S_RUN1W; end
                S_RUN1W: if (fht_done) begin k<=0; st<=S_ST1; end
                S_ST1: begin
                    W1mem[k[6:0]] <= fht_rdata;
                    if (k==8'd127) st<=S_FP; else k<=k+8'd1;
                end
                S_FP:  begin fp_start<=1'b1; st<=S_FPW; end
                S_FPW: if (fp_done) st<=S_DONE;
                S_DONE: begin done<=1'b1; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
