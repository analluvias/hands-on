// =============================================================================
// minisoc_mem_mux_tb.sv
//
// Testbench unitário do minisoc_mem_mux (Issue 1 — Semana 7).
//
// Cobre:
//   T1: sel=0 → m0 escreve e lê de volta (roteamento do mestre 0)
//   T2: sel=1 → m1 escreve e lê de volta (roteamento do mestre 1)
//   T3: memória compartilhada: m1 lê dado escrito por m0
//   T4: memória compartilhada: m0 lê dado escrito por m1
//   T5: mestre inativo (m0 com sel=1) não perturba a memória
//
// Instancia:
//   - u_mux : minisoc_mem_mux (DUT)
//   - u_mem : minisoc_memory (mock plugado na porta "Memory side")
//
// Verifica, ainda, o critério de aceite: a porta mem_* é a mesma que
// uma memória real usaria (trocar u_mem por uma macro não muda nada
// no mux nem nos acessores).
// =============================================================================

`timescale 1ns/1ps

module minisoc_mem_mux_tb;

    localparam int ADDR_W = 10;
    localparam int DATA_W = 32;

    // ----- Mestre 0 (MEMORY DATA) ------------------------------------------
    logic              m0_clk;
    logic [ADDR_W-1:0] m0_addr;
    logic [DATA_W-1:0] m0_wdata;
    logic              m0_wr_en;
    logic [DATA_W-1:0] m0_rdata;

    // ----- Mestre 1 (AES engine) -------------------------------------------
    logic              m1_clk;
    logic [ADDR_W-1:0] m1_addr;
    logic [DATA_W-1:0] m1_wdata;
    logic              m1_wr_en;
    logic [DATA_W-1:0] m1_rdata;

    // ----- Ownership -------------------------------------------------------
    logic              sel;

    // ----- Lado memória ----------------------------------------------------
    logic              mem_clk;
    logic [ADDR_W-1:0] mem_addr;
    logic [DATA_W-1:0] mem_wdata;
    logic              mem_wr_en;
    logic [DATA_W-1:0] mem_rdata;

    int errors = 0;

    // ----- DUT: mux --------------------------------------------------------
    minisoc_mem_mux #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_mux (
        .m0_clk   (m0_clk),
        .m0_addr  (m0_addr),
        .m0_wdata (m0_wdata),
        .m0_wr_en (m0_wr_en),
        .m0_rdata (m0_rdata),
        .m1_clk   (m1_clk),
        .m1_addr  (m1_addr),
        .m1_wdata (m1_wdata),
        .m1_wr_en (m1_wr_en),
        .m1_rdata (m1_rdata),
        .sel      (sel),
        .mem_clk  (mem_clk),
        .mem_addr (mem_addr),
        .mem_wdata(mem_wdata),
        .mem_wr_en(mem_wr_en),
        .mem_rdata(mem_rdata)
    );

    // ----- Mock de memória plugado atrás do mux ----------------------------
    minisoc_memory #(.ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_mem (
        .clk   (mem_clk),
        .addr  (mem_addr),
        .wdata (mem_wdata),
        .wr_en (mem_wr_en),
        .rdata (mem_rdata)
    );

    // ----- Clocks (frequências diferentes de propósito) --------------------
    initial m0_clk = 1'b0;
    always #5 m0_clk = ~m0_clk;   // 100 MHz

    initial m1_clk = 1'b0;
    always #3 m1_clk = ~m1_clk;   // ~166 MHz

    // ----- Tasks de acesso -------------------------------------------------
    task automatic m0_write(input logic [ADDR_W-1:0] a,
                            input logic [DATA_W-1:0] d);
        @(posedge m0_clk);
        m0_addr  <= a;
        m0_wdata <= d;
        m0_wr_en <= 1'b1;
        @(posedge m0_clk);
        m0_wr_en <= 1'b0;
    endtask

    task automatic m0_read(input logic [ADDR_W-1:0] a,
                           output logic [DATA_W-1:0] d);
        @(posedge m0_clk);
        m0_addr  <= a;
        m0_wr_en <= 1'b0;
        @(posedge m0_clk);   // memória captura mem[a] em rdata_q
        #1 d = m0_rdata;
    endtask

    task automatic m1_write(input logic [ADDR_W-1:0] a,
                            input logic [DATA_W-1:0] d);
        @(posedge m1_clk);
        m1_addr  <= a;
        m1_wdata <= d;
        m1_wr_en <= 1'b1;
        @(posedge m1_clk);
        m1_wr_en <= 1'b0;
    endtask

    task automatic m1_read(input logic [ADDR_W-1:0] a,
                           output logic [DATA_W-1:0] d);
        @(posedge m1_clk);
        m1_addr  <= a;
        m1_wr_en <= 1'b0;
        @(posedge m1_clk);
        #1 d = m1_rdata;
    endtask

    // ----- Estímulos -------------------------------------------------------
    logic [DATA_W-1:0] rd;

    initial begin
        // Init
        sel      = 1'b0;
        m0_addr  = '0; m0_wdata = '0; m0_wr_en = 1'b0;
        m1_addr  = '0; m1_wdata = '0; m1_wr_en = 1'b0;

        // Inicializa algumas posições via m0 (sel=0)
        m0_write(10'h000, 32'hDEAD_0000);
        m0_write(10'h001, 32'hDEAD_0001);

        // -------------------------------------------------------------------
        // T1: sel=0 — m0 escreve e lê de volta
        // -------------------------------------------------------------------
        sel = 1'b0;
        m0_write(10'h010, 32'hCAFE_0001);
        m0_read (10'h010, rd);
        if (rd !== 32'hCAFE_0001) begin
            $display("FAIL T1: m0 read %08h, expected CAFE_0001", rd);
            errors++;
        end else $display("PASS T1: m0 write/read");

        // -------------------------------------------------------------------
        // T2: sel=1 — m1 escreve e lê de volta
        // -------------------------------------------------------------------
        sel = 1'b1;
        #20;
        m1_write(10'h020, 32'hBEEF_0002);
        m1_read (10'h020, rd);
        if (rd !== 32'hBEEF_0002) begin
            $display("FAIL T2: m1 read %08h, expected BEEF_0002", rd);
            errors++;
        end else $display("PASS T2: m1 write/read");

        // -------------------------------------------------------------------
        // T3: m1 lê dado escrito por m0 (memória compartilhada)
        // -------------------------------------------------------------------
        m1_read(10'h010, rd);
        if (rd !== 32'hCAFE_0001) begin
            $display("FAIL T3: m1 read %08h, expected CAFE_0001", rd);
            errors++;
        end else $display("PASS T3: m1 sees m0 data");

        // -------------------------------------------------------------------
        // T4: m0 lê dado escrito por m1
        // -------------------------------------------------------------------
        sel = 1'b0;
        #20;
        m0_read(10'h020, rd);
        if (rd !== 32'hBEEF_0002) begin
            $display("FAIL T4: m0 read %08h, expected BEEF_0002", rd);
            errors++;
        end else $display("PASS T4: m0 sees m1 data");

        // -------------------------------------------------------------------
        // T5: mestre inativo (m0 com sel=1) não perturba a memória
        // -------------------------------------------------------------------
        sel = 1'b1;
        #20;
        m1_write(10'h030, 32'hAAAA_0003);

        // m0 tenta escrever com sel=1 (deve ser ignorado pelo mux)
        m0_addr  = 10'h030;
        m0_wdata = 32'hBAD_BAD0;
        m0_wr_en = 1'b1;
        @(posedge m0_clk);
        m0_wr_en = 1'b0;

        m1_read(10'h030, rd);
        if (rd !== 32'hAAAA_0003) begin
            $display("FAIL T5: inactive m0 disturbed memory, read %08h", rd);
            errors++;
        end else $display("PASS T5: inactive master ignored");

        // -------------------------------------------------------------------
        // Sumário
        // -------------------------------------------------------------------
        if (errors == 0) $display("=== ALL TESTS PASSED ===");
        else             $display("=== %0d TEST(S) FAILED ===", errors);
        $finish;
    end

    // Timeout de segurança
    initial begin
        #100_000;
        $display("TIMEOUT");
        $finish;
    end

endmodule