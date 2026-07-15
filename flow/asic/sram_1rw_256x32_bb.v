`default_nettype none

module sram_1rw_256x32 #(
    parameter ADDR_W   = 8,
    parameter DATA_W   = 32,
    parameter DEPTH    = 256,
    parameter INIT_VAL = 32'h0,
    parameter GEN_CHECK = 1
)(
    input  wire              clk,
    input  wire              cs_n,
    input  wire              we_n,
    input  wire [ADDR_W-1:0] addr,
    input  wire [DATA_W-1:0] wdata,
    output wire [DATA_W-1:0] rdata,
    input  wire [ADDR_W-1:0] raddr2,
    output wire [DATA_W-1:0] rdata2,
    input  wire [1:0]        wtag,
    output wire [1:0]        rtag,
    output wire [1:0]        rtag2
);

endmodule

`default_nettype wire
