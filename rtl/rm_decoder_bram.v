// ============================================================================
// HQC Reed-Muller decoder [128,8,64] x MULT -- FOLDED with a true-dual-port
// BRAM scratchpad and a REGISTERED 2-cycle butterfly (Phase 2.2).
//
// vs rm_decoder_folded.v (register file + combinational read muxes), this
// stores the 128 working values in one BRAM (frees LUTs) and uses registered
// reads -> a glitch-controlled datapath, the right substrate for masking +
// PROLEAD's glitch-extended probing model.
//
//   EXPAND : 128 cy   (mem[j] = ExpandAndSum)
//   FHT    : 7 passes x 64 butterflies x 2 cy (RD then WR)
//   PEAK   : 128 elems x 2 cy (RD then CMP) running argmax
// Memory control is combinational (driven by state); mem + read data are
// registered (BRAM). Matches hqc/reedmuller.py exactly.
// ============================================================================
`timescale 1ns/1ps

module rm_decoder_bram #(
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
    localparam S_IDLE=0, S_EXPAND=1, S_FRD=2, S_FWR=3, S_PRD=4, S_PCMP=5, S_DONE=6;

    reg [2:0] st;
    reg [7:0] jc;
    reg [2:0] pass;
    reg [6:0] bcnt;
    reg [6:0] prd_idx;

    // ExpandAndSum for current jc (MULT=3)
    wire signed [DW-1:0] fval =
          (cw[0*N + jc] ? -12'sd1 : 12'sd1)
        + (cw[1*N + jc] ? -12'sd1 : 12'sd1)
        + (cw[2*N + jc] ? -12'sd1 : 12'sd1);

    // Butterfly index generation (insert 0 at bit `pass`)
    wire [6:0] lowmask = (7'd1 << pass) - 7'd1;
    wire [7:0] jlo = ({1'b0,(bcnt & ~lowmask)} << 1) | (bcnt & lowmask);
    wire [7:0] jhi = jlo | (8'd1 << pass);

    // BRAM with registered reads (true dual port)
    (* ram_style = "block" *) reg signed [DW-1:0] mem [0:N-1];
    reg signed [DW-1:0] rdata_a, rdata_b;

    // Combinational memory control from the FSM state
    reg  [6:0] addr_a, addr_b;
    reg        we_a, we_b;
    reg  signed [DW-1:0] wdata_a, wdata_b;
    always @(*) begin
        addr_a = 7'd0; addr_b = 7'd0; we_a = 1'b0; we_b = 1'b0;
        wdata_a = {DW{1'b0}}; wdata_b = {DW{1'b0}};
        case (st)
            S_EXPAND: begin addr_a = jc[6:0]; wdata_a = fval; we_a = 1'b1; end
            S_FRD:    begin addr_a = jlo[6:0]; addr_b = jhi[6:0]; end
            S_FWR:    begin
                addr_a = jlo[6:0]; wdata_a = rdata_a + rdata_b; we_a = 1'b1;
                addr_b = jhi[6:0]; wdata_b = rdata_a - rdata_b; we_b = 1'b1;
            end
            S_PRD:    addr_a = jc[6:0];
            default:  ;
        endcase
    end

    always @(posedge clk) begin
        if (we_a) mem[addr_a] <= wdata_a;
        rdata_a <= mem[addr_a];
        if (we_b) mem[addr_b] <= wdata_b;
        rdata_b <= mem[addr_b];
    end

    // running argmax
    reg [DW-1:0] best_abs;
    reg [6:0]    best_loc;
    reg          best_neg;
    wire [DW-1:0] pabs = rdata_a[DW-1] ? (-rdata_a) : rdata_a;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; busy<=0; done<=0; byte_out<=0;
            jc<=0; pass<=0; bcnt<=0; prd_idx<=0;
            best_abs<=0; best_loc<=0; best_neg<=0;
        end else begin
            done<=1'b0;
            case (st)
                S_IDLE: if (start) begin busy<=1; jc<=0; st<=S_EXPAND; end
                S_EXPAND: if (jc==8'd127) begin pass<=0; bcnt<=0; st<=S_FRD; end
                          else jc<=jc+8'd1;
                S_FRD: st<=S_FWR;
                S_FWR: begin
                    if (bcnt==7'd63) begin
                        bcnt<=0;
                        if (pass==3'd6) begin jc<=0; st<=S_PRD; end
                        else begin pass<=pass+3'd1; st<=S_FRD; end
                    end else begin bcnt<=bcnt+7'd1; st<=S_FRD; end
                end
                S_PRD: begin prd_idx<=jc[6:0]; st<=S_PCMP; end
                S_PCMP: begin
                    if (prd_idx==7'd0) begin
                        best_abs<=pabs; best_loc<=7'd0; best_neg<=rdata_a[DW-1];
                    end else if (pabs > best_abs) begin
                        best_abs<=pabs; best_loc<=prd_idx; best_neg<=rdata_a[DW-1];
                    end
                    if (prd_idx==7'd127) st<=S_DONE;
                    else begin jc<=jc+8'd1; st<=S_PRD; end
                end
                S_DONE: begin byte_out<={best_neg,best_loc}; done<=1'b1; busy<=0; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
