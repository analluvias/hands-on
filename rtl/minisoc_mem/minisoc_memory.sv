// =============================================================================
// minisoc_memory.sv
//
// Memória comportamental SINGLE-PORT do MiniSoC AES.
//
// ESTA É A VERSÃO "MOCK" (modelo comportamental). No futuro será
// substituída por uma macro SRAM real com a MESMA interface single-port,
// sem necessidade de alterar o minisoc_mem_mux nem o top-level.
//
// Organização : 1024 palavras × 32 bits (4 KiB)
// Porta       : única, síncrona, single-port
// Reset       : sem reset funcional — o conteúdo NÃO é apagado pelo
//               reset global; o estado inicial do array é indeterminado
//               (§7.3 do Block Guide).
//
// Semântica:
//   - Escrita síncrona: mem[addr] <= wdata na borda de subida de clk
//     quando wr_en = 1.
//   - Leitura síncrona: rdata registrado (1 ciclo de latência),
//     atualizado apenas quando wr_en = 0 (sem alteração durante escrita).
//
// Ownership e mux ficam FORA desta memória — ver minisoc_mem_mux.sv.
// =============================================================================

`default_nettype none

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

    logic [DATA_W-1:0] mem [0:DEPTH-1];   // sem reset (§7.3)
    logic [DATA_W-1:0] rdata_q;

    always_ff @(posedge clk) begin
        if (wr_en) begin
            mem[addr] <= wdata;
        end else begin
            rdata_q <= mem[addr];
        end
    end

    assign rdata = rdata_q;

endmodule

`default_nettype wire