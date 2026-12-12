// ============================================================
// Blackbox: minisoc_memory
// Modelo vazio para síntese (Mock de SRAM single-port)
// ============================================================
module minisoc_memory #(
    parameter int ADDR_W = 10,
    parameter int DATA_W = 32,
    parameter int DEPTH  = 1024
) (
    input  logic              clk,
    input  logic [ADDR_W-1:0] addr,
    input  logic [DATA_W-1:0] wdata,
    input  logic              wr_en,
    output logic [DATA_W-1:0] rdata
);
// Corpo intencionalmente vazio
endmodule