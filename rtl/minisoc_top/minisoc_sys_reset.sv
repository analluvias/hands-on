// =============================================================================
// minisoc_sys_reset.sv
//
// Sequenciador de reset do DOMÍNIO DO SISTEMA (Issue 3, Semana 7).
//
// Implementa §4.2: o domínio do sistema (AES engine) só sai de reset quando
// AMBAS as condições forem satisfeitas:
//   (a) o PLL liberou o clock          → pll_locked = 1
//   (b) transcorreram N ciclos de sys_clk após (a)  → SYS_RST_CYCLES
//
// Semântica (reset synchronizer clássico):
//   - ASSERT assíncrono: sys_rst_n = 0 imediatamente se rst_n=0 OU
//     pll_locked=0. Isso cobre o caso em que o PLL perde lock em runtime.
//   - DEASSERT síncrono: sys_rst_n sobe APÓS SYS_RST_CYCLES bordas de
//     subida de sys_clk com pll_locked=1, evitando race de reset.
//
// O contador REINICIA do zero se pll_locked cair. Isso garante que, após
// uma perda e retomada de lock, a sequência de N ciclos seja novamente
// respeitada (não há "atalho").
//
// sys_clk é gated por pll_locked (ver minisoc_pll_mock). Portanto só há
// bordas de sys_clk quando pll_locked=1 — o contador naturalmente nunca
// avança antes de (a) ser verdadeiro.
// =============================================================================

`default_nettype none

module minisoc_sys_reset #(
    // Número de ciclos de sys_clk que o domínio do sistema deve permanecer
    // em reset APÓS pll_locked=1. AJUSTAR conforme §4.2 do Block Guide.
    parameter int SYS_RST_CYCLES = 32
) (
    input  logic sys_clk,       // sys_clk gated (PLL)
    input  logic pll_locked,    // do PLL (domínio clk)
    input  logic rst_n,         // reset global assíncrono
    output logic sys_rst_n      // reset do domínio do sistema
);

    // Largura mínima para contar até SYS_RST_CYCLES-1
    localparam int CNT_W = (SYS_RST_CYCLES <= 2) ? 1 : $clog2(SYS_RST_CYCLES);

    // Asserção assíncrona: basta rst_n=0 OU pll_locked=0
    wire arst_n = rst_n & pll_locked;

    logic [CNT_W-1:0] cnt_q;
    logic             ready_q;

    always_ff @(posedge sys_clk or negedge arst_n) begin
        if (!arst_n) begin
            cnt_q   <= '0;
            ready_q <= 1'b0;
        end else if (cnt_q < (SYS_RST_CYCLES - 1)) begin
            cnt_q <= cnt_q + 1'b1;
        end else begin
            ready_q <= 1'b1;
        end
    end

    // Saída combinacional: assíncrona no assert (arst_n) e síncrona
    // no deassert (ready_q foi registrado em sys_clk).
    assign sys_rst_n = arst_n & ready_q;

endmodule

`default_nettype wire