`timescale 1ns/1ps
`default_nettype none

// =============================================================================
// minisoc_memory_tb.sv
//
// Testbench de INTEGRAÇÃO mux + memória (Semana 7, Issue 1).
//
// REFATORADO: antes testava minisoc_memory com o mux interno. Agora instancia
// minisoc_mem_mux (combinacional, externo) + minisoc_memory (single-port).
// A sequência de testes é a mesma, exercitando o par como um todo:
//
//   T1: external owner (sel=0) escreve e lê de volta
//   T2: switch para AES owner (sel=1); AES escreve/lê, e vê dado gravado
//       pelo externo (persistência através da troca de ownership)
//   T3: switch de volta para external owner; externo vê dado gravado pelo
//       AES (persistência na direção oposta)
//
// Cobertura adicional:
//   - clocks assíncronos (mem 100 MHz, aes 200 MHz) para estressar a troca
//   - troca de ownership sempre com ambos os clocks em nível baixo
//     (evita geração de borda espúria no memif_clk combinacional)
//   - verificação de que a memória single-port plugada atrás do mux
//     preserva conteúdo entre donos
//
// Nota: o mux em si (roteamento puro por ownership, mestre inativo
// ignorado) é coberto unitariamente em minisoc_mem_mux_tb.sv.
// =============================================================================

module minisoc_memory_tb;

    // -------------------------------------------------------------------------
    // Clocks (assíncronos entre si, para estressar a troca de ownership)
    // -------------------------------------------------------------------------
    logic mem_clk = 1'b0;               // m0 (external MEMORY DATA)
    logic aes_clk = 1'b0;               // m1 (AES engine)
    always #5.0  mem_clk = ~mem_clk;    // 100 MHz
    always #2.5  aes_clk = ~aes_clk;    // 200 MHz

    // -------------------------------------------------------------------------
    // Sinais do mestre 0 (MEMORY DATA externo)
    // -------------------------------------------------------------------------
    logic [31:0] mem_i_data  = '0;
    logic        mem_i_wr_en = 1'b0;
    logic [9:0]  mem_i_addr  = '0;
    logic [31:0] mem_o_data;

    // -------------------------------------------------------------------------
    // Sinais do mestre 1 (AES engine)
    // -------------------------------------------------------------------------
    logic [9:0]  aes_addr  = '0;
    logic [31:0] aes_wdata = '0;
    logic        aes_wr_en = 1'b0;
    logic [31:0] aes_rdata;

    // -------------------------------------------------------------------------
    // Ownership
    // -------------------------------------------------------------------------
    logic mem_sel_aes = 1'b0;

    // -------------------------------------------------------------------------
    // Barramento interno mux <-> memória (nomes memif_* para evitar
    // ambiguidade com os clocks do TB)
    // -------------------------------------------------------------------------
    logic        memif_clk;
    logic [9:0]  memif_addr;
    logic [31:0] memif_wdata;
    logic        memif_wr_en;
    logic [31:0] memif_rdata;

    // -------------------------------------------------------------------------
    // DUT 1: mux externo (puramente combinacional)
    // -------------------------------------------------------------------------
    minisoc_mem_mux #(
        .ADDR_W (10),
        .DATA_W (32)
    ) u_mux (
        .m0_clk   (mem_clk),
        .m0_addr  (mem_i_addr),
        .m0_wdata (mem_i_data),
        .m0_wr_en (mem_i_wr_en),
        .m0_rdata (mem_o_data),
        .m1_clk   (aes_clk),
        .m1_addr  (aes_addr),
        .m1_wdata (aes_wdata),
        .m1_wr_en (aes_wr_en),
        .m1_rdata (aes_rdata),
        .sel      (mem_sel_aes),
        .mem_clk  (memif_clk),
        .mem_addr (memif_addr),
        .mem_wdata(memif_wdata),
        .mem_wr_en(memif_wr_en),
        .mem_rdata(memif_rdata)
    );

    // -------------------------------------------------------------------------
    // DUT 2: memória single-port (o "mock" plugável; amanhã, SRAM real)
    // -------------------------------------------------------------------------
    minisoc_memory #(
        .ADDR_W (10),
        .DATA_W (32),
        .DEPTH  (1024)
    ) u_mem (
        .clk   (memif_clk),
        .addr  (memif_addr),
        .wdata (memif_wdata),
        .wr_en (memif_wr_en),
        .rdata (memif_rdata)
    );

    // -------------------------------------------------------------------------
    // Helpers (drivers em negedge; amostram após posedge + #1)
    // -------------------------------------------------------------------------
    int errors = 0;

    task automatic ext_write(input logic [9:0] a, input logic [31:0] d);
        @(negedge mem_clk);
        mem_i_addr  = a;
        mem_i_data  = d;
        mem_i_wr_en = 1'b1;
        @(negedge mem_clk);
        mem_i_wr_en = 1'b0;
    endtask

    task automatic ext_read(input logic [9:0] a, output logic [31:0] d);
        @(negedge mem_clk);
        mem_i_addr  = a;
        mem_i_wr_en = 1'b0;
        @(posedge mem_clk);
        #1 d = mem_o_data;
    endtask

    task automatic aes_write(input logic [9:0] a, input logic [31:0] d);
        @(negedge aes_clk);
        aes_addr  = a;
        aes_wdata = d;
        aes_wr_en = 1'b1;
        @(negedge aes_clk);
        aes_wr_en = 1'b0;
    endtask

    task automatic aes_read(input logic [9:0] a, output logic [31:0] d);
        @(negedge aes_clk);
        aes_addr  = a;
        aes_wr_en = 1'b0;
        @(posedge aes_clk);
        #1 d = aes_rdata;
    endtask

    logic [31:0] rd;

    // -------------------------------------------------------------------------
    // Sequência
    // -------------------------------------------------------------------------
    initial begin
        $display("=== minisoc_mem_mux + minisoc_memory TB (Semana 7) ===");

        // --- T1: external owner (sel=0) -------------------------------------
        $display("[T1] External write/read");
        mem_sel_aes = 1'b0;
        @(posedge mem_clk); @(posedge mem_clk);

        ext_write(10'd0,    32'hDEAD_BEEF);
        ext_write(10'd1,    32'hCAFE_BABE);
        ext_write(10'd1023, 32'hA5A5_A5A5);

        ext_read(10'd0,    rd); if (rd !== 32'hDEAD_BEEF) begin $error("[T1] addr0    got %h", rd); errors++; end
        ext_read(10'd1,    rd); if (rd !== 32'hCAFE_BABE) begin $error("[T1] addr1    got %h", rd); errors++; end
        ext_read(10'd1023, rd); if (rd !== 32'hA5A5_A5A5) begin $error("[T1] addr1023 got %h", rd); errors++; end

        // --- T2: switch para AES owner (sel=1) ------------------------------
        // Troca com ambos os clocks em nível baixo: memif_clk passa de
        // mem_clk(0) para aes_clk(0) sem borda espúria.
        $display("[T2] Switch to AES owner");
        @(negedge mem_clk); @(negedge aes_clk);
        mem_sel_aes = 1'b1;
        repeat (2) @(posedge aes_clk);

        // AES escreve em 0 e 1
        aes_write(10'd0, 32'h1111_1111);
        aes_write(10'd1, 32'h2222_2222);

        // Lê de volta o que AES escreveu
        aes_read(10'd0, rd); if (rd !== 32'h1111_1111) begin $error("[T2] addr0 got %h", rd); errors++; end
        aes_read(10'd1, rd); if (rd !== 32'h2222_2222) begin $error("[T2] addr1 got %h", rd); errors++; end

        // Lê o que o externo escreveu antes (addr 1023) — persistência
        aes_read(10'd1023, rd); if (rd !== 32'hA5A5_A5A5) begin $error("[T2] addr1023 got %h", rd); errors++; end

        // --- T3: switch de volta para external owner (sel=0) ----------------
        $display("[T3] Switch back to external owner");
        @(negedge aes_clk); @(negedge mem_clk);
        mem_sel_aes = 1'b0;
        repeat (2) @(posedge mem_clk);

        // Externo vê o que AES escreveu (persistência inversa)
        ext_read(10'd0, rd); if (rd !== 32'h1111_1111) begin $error("[T3] addr0 got %h", rd); errors++; end
        ext_read(10'd1, rd); if (rd !== 32'h2222_2222) begin $error("[T3] addr1 got %h", rd); errors++; end

        // Externo vê o próprio dado original em addr 1023
        ext_read(10'd1023, rd); if (rd !== 32'hA5A5_A5A5) begin $error("[T3] addr1023 got %h", rd); errors++; end

        // --- Resultado -------------------------------------------------------
        if (errors == 0) $display("=== ALL PASS ===");
        else             $display("=== FAIL: %0d error(s) ===", errors);
        $finish;
    end

    initial begin
        $fsdbDumpfile("mem.fsdb");
        $fsdbDumpvars(0, minisoc_memory_tb);
        #200_000;
        $error("TIMEOUT");
        $finish;
    end

endmodule

`default_nettype wire