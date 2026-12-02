// =============================================================================
// minisoc_mem_mux.sv
//
// Multiplexador de ownership da memória compartilhada do MiniSoC AES.
// (Issue 1 — Semana 7)
//
// Mux PURAMENTE COMBINACIONAL que seleciona qual dos dois mestres
// (MEMORY DATA externo / AES engine) dirige a porta única da memória.
//
// Fica FORA do wrapper de memória. A memória em si (hoje um mock
// comportamental — minisoc_memory.sv —, no futuro uma macro SRAM real)
// pluga na porta "Memory side" sem conhecer os acessores.
//
// Contrato de ownership (§7.2 do Block Guide):
//   - sel = 0 : MEMORY DATA externo (m0_*) dirige a memória.
//   - sel = 1 : AES engine (m1_*) dirige a memória.
//   - A troca é contratual: firmware só alterna sel com o AES ocioso e
//     sem acesso externo em andamento. O mux NÃO implementa handshake
//     nem arbitragem — apenas roteia.
//
// Leitura:
//   - O rdata da memória (registrado internamente na memória, 1 ciclo
//     de latência) é distribuído para AMBOS os mestres. Como apenas o
//     mestre ativo (pelo contrato) está em transação, o inativo ignora.
//
// Substituição de memória:
//   - A porta "Memory side" é genérica (ADDR_W/DATA_W parametrizáveis).
//     Trocar o mock pela memória real NÃO exige alteração no mux nem no
//     top-level: apenas a instância conectada a mem_* muda.
// =============================================================================

`default_nettype none

module minisoc_mem_mux #(
    parameter int ADDR_W = 10,
    parameter int DATA_W = 32
) (
    // ----- Mestre 0: MEMORY DATA externo (domínio mem_clk) ----------------
    input  logic              m0_clk,
    input  logic [ADDR_W-1:0] m0_addr,
    input  logic [DATA_W-1:0] m0_wdata,
    input  logic              m0_wr_en,
    output logic [DATA_W-1:0] m0_rdata,

    // ----- Mestre 1: AES engine (domínio sys_clk) -------------------------
    input  logic              m1_clk,
    input  logic [ADDR_W-1:0] m1_addr,
    input  logic [DATA_W-1:0] m1_wdata,
    input  logic              m1_wr_en,
    output logic [DATA_W-1:0] m1_rdata,

    // ----- Ownership ------------------------------------------------------
    input  logic              sel,       // 0 = m0, 1 = m1

    // ----- Lado memória (genérico — plug mock ou memória real) ------------
    output logic              mem_clk,
    output logic [ADDR_W-1:0] mem_addr,
    output logic [DATA_W-1:0] mem_wdata,
    output logic              mem_wr_en,
    input  logic [DATA_W-1:0] mem_rdata
);

    always_comb begin
        if (sel) begin
            mem_clk   = m1_clk;
            mem_addr  = m1_addr;
            mem_wdata = m1_wdata;
            mem_wr_en = m1_wr_en;
        end else begin
            mem_clk   = m0_clk;
            mem_addr  = m0_addr;
            mem_wdata = m0_wdata;
            mem_wr_en = m0_wr_en;
        end
    end

    // Broadcast do rdata: o contrato de ownership garante que apenas o
    // mestre ativo está em transação; o inativo ignora o valor.
    assign m0_rdata = mem_rdata;
    assign m1_rdata = mem_rdata;

endmodule

`default_nettype wire