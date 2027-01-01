// =============================================================================
// minisoc_memory_wrapper.sv — W10-04
//
// Wrapper que casa o nome parametrizado do netlist
// (minisoc_memory_ADDR_W10_DATA_W32_DEPTH1024) com o modelo comportamental
// minisoc_memory #(.ADDR_W(10), .DATA_W(32), .DEPTH(1024)).
//
// O DC renomeia módulos parametrizados com sufixo _ADDR_W<...>_DATA_W<...>_
// DEPTH<...>; o VCS não casa esse nome com o module minisoc_memory do RTL.
// Este wrapper é a ponte.
// =============================================================================

`default_nettype none

module minisoc_memory_ADDR_W10_DATA_W32_DEPTH1024 (
    input  logic        clk,
    input  logic [9:0]  addr,
    input  logic [31:0] wdata,
    input  logic        wr_en,
    output logic [31:0] rdata
);

    minisoc_memory #(
        .ADDR_W (10),
        .DATA_W (32),
        .DEPTH  (1024)
    ) u_mem (
        .clk   (clk),
        .addr  (addr),
        .wdata (wdata),
        .wr_en (wr_en),
        .rdata (rdata)
    );

endmodule

`default_nettype wire