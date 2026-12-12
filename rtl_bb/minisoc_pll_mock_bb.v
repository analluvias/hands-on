// ============================================================
// Blackbox: minisoc_pll_mock
// Modelo vazio para síntese (Macro/Blackbox)
// ============================================================
module minisoc_pll_mock #(
    parameter int LOCK_CYCLES = 16
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       pll_enable,
    input  logic [1:0] pll_div_sel,
    output logic       pll_locked,
    output logic       sys_clk
);
// Corpo intencionalmente vazio
endmodule