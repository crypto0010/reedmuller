// 128-point Fast Hadamard Transform engine (linear). Used per arithmetic share
// in the masked decoder -- each share is uniform, so a plain FHT on it leaks
// nothing (no masking needed). Load 128 values, start, then read the result.
//   FHT: 7 passes x 64 in-place butterflies (a,b)->(a+b,a-b), 1 cycle each.
`timescale 1ns/1ps

module fht_engine #(parameter W = 12, parameter N = 128) (
    input  wire         clk, rst_n,
    input  wire [6:0]   wr_addr,
    input  wire [W-1:0] wr_data,
    input  wire         wr_en,
    input  wire         start,
    output reg          busy, done,
    input  wire [6:0]   rd_addr,
    output wire [W-1:0] rd_data
);
    reg signed [W-1:0] mem [0:N-1];
    assign rd_data = mem[rd_addr];

    reg [2:0] pass;
    reg [6:0] bcnt;
    localparam S_IDLE=0, S_FHT=1, S_DONE=2;
    reg [1:0] st;

    wire [6:0] lowmask = (7'd1 << pass) - 7'd1;
    wire [7:0] jlo = ({1'b0,(bcnt & ~lowmask)} << 1) | (bcnt & lowmask);
    wire [7:0] jhi = jlo | (8'd1 << pass);
    wire signed [W-1:0] a = mem[jlo[6:0]];
    wire signed [W-1:0] b = mem[jhi[6:0]];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin st<=S_IDLE; busy<=0; done<=0; pass<=0; bcnt<=0; end
        else begin
            done<=1'b0;
            case (st)
                S_IDLE: begin
                    if (wr_en) mem[wr_addr] <= wr_data;
                    if (start) begin busy<=1; pass<=0; bcnt<=0; st<=S_FHT; end
                end
                S_FHT: begin
                    mem[jlo[6:0]] <= a + b;
                    mem[jhi[6:0]] <= a - b;
                    if (bcnt == 7'd63) begin
                        bcnt<=0;
                        if (pass == 3'd6) st<=S_DONE;
                        else pass<=pass+3'd1;
                    end else bcnt<=bcnt+7'd1;
                end
                S_DONE: begin done<=1'b1; busy<=0; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
