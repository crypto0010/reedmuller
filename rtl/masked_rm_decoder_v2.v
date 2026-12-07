// ============================================================================
// First-order masked HQC Reed-Muller decoder, revision 2 (domain-separated).
//
//   cw (2 Boolean shares) -> masked_expand_v2 --f0--> fht_stream (domain 0) --+
//                                             \-f1--> fht_stream (domain 1) --+
//                                       masked_findpeaks_v2 <-(w0,w1 streams)-+
//                                             -> 2 Boolean shares of the byte
//
// Design rule enforced throughout: no register, delay-line cell or
// combinational cone (incl. multiplexers and shared engines) carries values
// of both shares, except the masked cross-domain products inside DOM gadgets.
// Rev. 1 reused ONE FHT engine for both shares through a write-data
// multiplexer (f0/f1 in one cone) -- removed here; the streaming FHT is small
// enough to instantiate once per share. `rnd_in` must be fresh every cycle.
// ============================================================================
`timescale 1ns/1ps

module masked_rm_decoder_v2 #(parameter MULT = 3, parameter W = 12) (
    input  wire                 clk, rst_n, start,
    input  wire [128*MULT-1:0]  cw0, cw1,
    input  wire [63:0]          rnd_in,
    output reg                  done,
    output wire [7:0]           byte0, byte1
);
    localparam S_IDLE=0, S_EXP=1, S_FHT=2, S_FP=3, S_FPW=4, S_DONE=5;
    reg [2:0] st;
    reg exp_start, fht_start, fp_start;

    wire exp_valid, exp_done;
    wire [W-1:0] f0, f1;
    masked_expand_v2 #(.MULT(MULT),.W(W)) u_exp (.clk(clk),.rst_n(rst_n),
        .start(exp_start),.cw0(cw0),.cw1(cw1),.rnd(rnd_in[3*W-1:0]),
        .out_valid(exp_valid),.f0(f0),.f1(f1),.done(exp_done));

    wire fp_pop;
    wire [W-1:0] w0, w1;
    wire fb0, fb1, fd0, fd1;
    // Share domains are kept in separate hierarchies (no cross-share LUT combining)
    // and can be floorplanned apart (fpga/build_v2/silicon/share_floorplan.xdc).
    (* keep_hierarchy = "yes" *)
    fht_stream #(.W(W)) u_fht0 (.clk(clk),.rst_n(rst_n),.in_valid(exp_valid),
        .in_data(f0),.start(fht_start),.busy(fb0),.done(fd0),
        .out_pop(fp_pop),.out_data(w0));
    (* keep_hierarchy = "yes" *)
    fht_stream #(.W(W)) u_fht1 (.clk(clk),.rst_n(rst_n),.in_valid(exp_valid),
        .in_data(f1),.start(fht_start),.busy(fb1),.done(fd1),
        .out_pop(fp_pop),.out_data(w1));

    wire fp_done;
    masked_findpeaks_v2 #(.W(W)) u_fp (.clk(clk),.rst_n(rst_n),.start(fp_start),
        .pop(fp_pop),.wsh0_in(w0),.wsh1_in(w1),.rnd_in(rnd_in),
        .done(fp_done),.byte0(byte0),.byte1(byte1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=S_IDLE; done<=0; exp_start<=0; fht_start<=0; fp_start<=0;
        end else begin
            done<=0; exp_start<=0; fht_start<=0; fp_start<=0;
            case (st)
                S_IDLE: if (start) begin exp_start<=1'b1; st<=S_EXP; end
                S_EXP:  if (exp_done) begin fht_start<=1'b1; st<=S_FHT; end
                S_FHT:  if (fd0) begin fp_start<=1'b1; st<=S_FPW; end
                S_FPW:  if (fp_done) st<=S_DONE;
                S_DONE: begin done<=1'b1; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
