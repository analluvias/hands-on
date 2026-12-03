// =============================================================================
// minisoc_top_e2e_tb.sv — End-to-end do MiniSoC (Issue 4 + Issue 5, Semana 7).
//
// Percorre os 14 passos do modelo de programação (§9 do Block Guide):
//
//   MEMORY DATA  → SPI  → PLL  → AES  → SPI(status) → MEMORY DATA
//
// Vetor: FIPS-197 Appendix B (ECB-128, 1 bloco).
//   KEY = 2b7e151628aed2a6abf7158809cf4f3c
//   PT  = 3243f6a8885a308d313198a2e0370734
//   CT  = 3925841d02dc09fbdc118597196a0b32
//
// PARAMETRIZAÇÃO VIA PLUSARG:
//   +PLL_DIV=1   (default) — testa ÷1
//   +PLL_DIV=2   — testa ÷2 (reproduz violações CDC da Issue 5)
//   +PLL_DIV=4   — testa ÷4
//   +PLL_DIV=8   — testa ÷8
//
// Aleatoriza a fase de inicio (offset de 0..7 ciclos clk) para estressar
// a relação de fase clk × sys_clk e reproduzir perda de pulso de
// cmd_start (violação #1 documentada em docs/reports/cdc_report.md).
//
// Layout de memória (§7.1):
//   mem[4i+0] = bits [127:96]   mem[4i+2] = bits [63:32]
//   mem[4i+1] = bits [ 95:64]   mem[4i+3] = bits [31: 0]
//
// Registradores (§6):
//   0x00..0x03 KEY0..3     0x0A NUM_BLOCKS
//   0x0B AES_CONTROL       0x0C AES_STATUS
//   0x0E SYSTEM_CONTROL    0x0F SYSTEM_STATUS (PLL_LOCKED)
//   0x3F NOP
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module minisoc_top_e2e_tb;

    // =========================================================================
    // Parâmetros
    // =========================================================================
    localparam int SPI_HALF     = 10;   // sclk = 50 MHz
    localparam int SPI_CS_SETUP = 20;
    localparam int SPI_CS_HOLD  = 20;
    localparam int SPI_CS_IDLE  = 200;  // > 50 ns (permite CDC de read_data_q)
    localparam int MAX_POLLS    = 100;

    // Vetor FIPS-197 App. B
    localparam logic [127:0] PT  = 128'h3243f6a8885a308d313198a2e0370734;
    localparam logic [127:0] CT  = 128'h3925841d02dc09fbdc118597196a0b32;
    localparam logic [127:0] KEY = 128'h2b7e151628aed2a6abf7158809cf4f3c;

    // Endereços de registrador
    localparam logic [5:0] ADDR_KEY0      = 6'h00;
    localparam logic [5:0] ADDR_KEY1      = 6'h01;
    localparam logic [5:0] ADDR_KEY2      = 6'h02;
    localparam logic [5:0] ADDR_KEY3      = 6'h03;
    localparam logic [5:0] ADDR_NUM_BLKS  = 6'h0A;
    localparam logic [5:0] ADDR_AES_CTRL  = 6'h0B;
    localparam logic [5:0] ADDR_AES_STAT  = 6'h0C;
    localparam logic [5:0] ADDR_SYS_CTRL  = 6'h0E;
    localparam logic [5:0] ADDR_SYS_STAT  = 6'h0F;
    localparam logic [5:0] ADDR_NOP       = 6'h3F;

    // =========================================================================
    // PLL_DIV via plusarg
    // =========================================================================
    int pll_div = 1;

    function automatic logic [1:0] div_sel_bits(input int div);
        case (div)
            1:       return 2'b00;
            2:       return 2'b01;
            4:       return 2'b10;
            8:       return 2'b11;
            default: return 2'b00;
        endcase
    endfunction

    // Monta o valor de SYSTEM_CONTROL para o div escolhido
    function automatic logic [31:0] sys_ctrl_word(input int div,
                                                  input logic pll_en,
                                                  input logic mem_sel);
        return {28'd0, div_sel_bits(div), pll_en, mem_sel};
    endfunction

    // =========================================================================
    // Clocks
    //   clk     : referência always-on (SPI core, PLL ref)
    //   mem_clk : MEMORY DATA (fase oposta — evita glitch do memif_clk)
    // =========================================================================
    logic clk     = 1'b0;
    logic mem_clk = 1'b1;
    always #5.0 clk     = ~clk;
    always #5.0 mem_clk = ~mem_clk;

    // =========================================================================
    // DUT ports
    // =========================================================================
    logic         rst_n = 1'b0;

    logic         spi_sclk = 1'b0;
    logic         spi_cs_n = 1'b1;
    logic         spi_mosi = 1'b0;
    logic         spi_miso;

    logic [31:0]  mem_i_data  = '0;
    logic         mem_i_wr_en = 1'b0;
    logic [9:0]   mem_i_addr  = '0;
    logic [31:0]  mem_o_data;

    minisoc_top u_dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .spi_sclk    (spi_sclk),
        .spi_cs_n    (spi_cs_n),
        .spi_mosi    (spi_mosi),
        .spi_miso    (spi_miso),
        .mem_clk     (mem_clk),
        .mem_i_data  (mem_i_data),
        .mem_i_wr_en (mem_i_wr_en),
        .mem_i_addr  (mem_i_addr),
        .mem_o_data  (mem_o_data)
    );

    // =========================================================================
    // Contadores globais
    // =========================================================================
    int errors = 0;

    // =========================================================================
    // SPI master (Mode 0)
    // =========================================================================
    task automatic spi_xfer(input logic [39:0] mosi_bits,
                            output logic [39:0] miso_bits);
        logic [39:0] mo, mi;
        mo = mosi_bits;
        mi = '0;

        spi_cs_n = 1'b0;
        spi_sclk = 1'b0;
        #(SPI_CS_SETUP);

        for (int i = 39; i >= 0; i--) begin
            spi_mosi = mo[i];
            #(SPI_HALF);
            spi_sclk = 1'b1;
            mi[i] = spi_miso;
            #(SPI_HALF);
            spi_sclk = 1'b0;
        end

        #(SPI_CS_HOLD);
        spi_cs_n = 1'b1;
        #(SPI_CS_IDLE);

        miso_bits = mi;
    endtask

    task automatic spi_write(input logic [5:0] addr, input logic [31:0] data);
        logic [39:0] mi;
        spi_xfer({1'b0, addr, 1'b0, data}, mi);
    endtask

    task automatic spi_read(input logic [5:0] addr, output logic [31:0] data);
        logic [39:0] mi;
        spi_xfer({1'b1, addr, 1'b0, 32'h0}, mi);       // dispara leitura
        spi_xfer({1'b1, ADDR_NOP, 1'b0, 32'h0}, mi);   // recebe valor
        data = mi[31:0];
    endtask

    // =========================================================================
    // MEMORY DATA helpers
    // =========================================================================
    task automatic ext_mem_write(input logic [9:0] addr, input logic [31:0] data);
        @(negedge mem_clk);
        mem_i_addr  = addr;
        mem_i_data  = data;
        mem_i_wr_en = 1'b1;
        @(negedge mem_clk);
        mem_i_wr_en = 1'b0;
    endtask

    task automatic ext_mem_read(input logic [9:0] addr, output logic [31:0] data);
        @(negedge mem_clk);
        mem_i_addr  = addr;
        mem_i_wr_en = 1'b0;
        @(posedge mem_clk);
        #1 data = mem_o_data;
    endtask

    // =========================================================================
    // Report helpers
    // =========================================================================
    task automatic pass(input int step, input string msg);
        $display("[PASS] Step %2d: %s", step, msg);
    endtask

    task automatic fail(input int step, input string msg);
        $display("[FAIL] Step %2d: %s", step, msg);
        errors++;
    endtask

    // =========================================================================
    // Sequência
    // =========================================================================
    logic [31:0] rd;
    int          phase_offset;

    initial begin
        // Lê PLL_DIV
        if (!$value$plusargs("PLL_DIV=%d", pll_div)) pll_div = 1;
        if (pll_div != 1 && pll_div != 2 && pll_div != 4 && pll_div != 8) begin
            $fatal(1, "PLL_DIV must be 1, 2, 4, or 8 (got %0d)", pll_div);
        end
        phase_offset = $urandom_range(0, 7);

        $display("=================================================");
        $display(" MiniSoC Top — End-to-End");
        $display(" 14 passos §9  |  PLL_DIV = ÷%0d  |  phase_offset = %0d",
                 pll_div, phase_offset);
        $display(" Vetor: FIPS-197 App.B (ECB-128, 1 bloco)");
        $display("=================================================\n");

        // Reset
        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;

        // Fase aleatória: varia alinhamento clk ↔ futuro sys_clk
        repeat (phase_offset) @(posedge clk);
        repeat (10) @(posedge clk);

        // =====================================================================
        // Step 1 — Carrega plaintext na memória (external owns)
        // =====================================================================
        begin
            logic ok = 1'b1;
            ext_mem_write(10'd0, PT[127:96]);
            ext_mem_write(10'd1, PT[ 95:64]);
            ext_mem_write(10'd2, PT[ 63:32]);
            ext_mem_write(10'd3, PT[ 31: 0]);
            ext_mem_read(10'd0, rd); if (rd !== PT[127:96]) ok = 0;
            ext_mem_read(10'd1, rd); if (rd !== PT[ 95:64]) ok = 0;
            ext_mem_read(10'd2, rd); if (rd !== PT[ 63:32]) ok = 0;
            ext_mem_read(10'd3, rd); if (rd !== PT[ 31: 0]) ok = 0;
            if (ok) pass(1, "Load plaintext to memory (4 words)");
            else    fail(1, "Load plaintext to memory (readback mismatch)");
        end

        // Steps 2..5 — KEY0..3
        spi_write(ADDR_KEY0, KEY[127:96]);  pass(2, "Write KEY0");
        spi_write(ADDR_KEY1, KEY[ 95:64]);  pass(3, "Write KEY1");
        spi_write(ADDR_KEY2, KEY[ 63:32]);  pass(4, "Write KEY2");
        spi_write(ADDR_KEY3, KEY[ 31: 0]);  pass(5, "Write KEY3");

        // Step 6 — NUM_BLOCKS = 1
        spi_write(ADDR_NUM_BLKS, 32'd1);
        pass(6, "Write NUM_BLOCKS = 1");

        // Step 7 — AES_CONTROL (ECB, enc, START=0)
        spi_write(ADDR_AES_CTRL, 32'h0000_0000);
        pass(7, "Write AES_CONTROL (ECB, enc, no START)");

        // Step 8 — SYSTEM_CONTROL (PLL_ENABLE=1, div=PLL_DIV, MEM_SEL=0)
        spi_write(ADDR_SYS_CTRL, sys_ctrl_word(pll_div, 1'b1, 1'b0));
        pass(8, $sformatf("Write SYSTEM_CONTROL (PLL_ENABLE=1, ÷%0d)", pll_div));

        // Step 9 — Poll SYSTEM_STATUS.PLL_LOCKED
        begin
            int n;
            logic locked = 0;
            for (n = 0; n < MAX_POLLS && !locked; n++) begin
                spi_read(ADDR_SYS_STAT, rd);
                locked = rd[0];
            end
            if (locked) pass(9, $sformatf("PLL locked (after %0d poll(s))", n));
            else        fail(9, "PLL never locked");
        end

        // Step 10 — SYSTEM_CONTROL (MEM_SEL_AES=1, PLL_ENABLE=1, div=PLL_DIV)
        spi_write(ADDR_SYS_CTRL, sys_ctrl_word(pll_div, 1'b1, 1'b1));
        pass(10, "Write SYSTEM_CONTROL (MEM_SEL_AES=1)");

        // Step 11 — AES_CONTROL (START=1, ECB, enc)
        spi_write(ADDR_AES_CTRL, 32'h0000_0001);
        pass(11, "Write AES_CONTROL (START=1)");

        // Step 12 — Poll AES_STATUS.DONE
        begin
            int n;
            logic done = 0, err = 0;
            for (n = 0; n < MAX_POLLS && !done && !err; n++) begin
                spi_read(ADDR_AES_STAT, rd);
                done = rd[1];
                err  = rd[2];
            end
            if (!done && !err) begin
                fail(12, "AES never completed (timeout polling) — START likely LOST");
            end else if (err) begin
                fail(12, "AES set ERROR=1 (invalid config)");
            end else if (rd[11:3] !== 9'd1) begin
                fail(12, $sformatf("AES_STATUS.BLOCKS_DONE=%0d, expected 1", rd[11:3]));
            end else if (rd[0] !== 1'b0) begin
                fail(12, "AES_STATUS.BUSY still 1 after DONE");
            end else begin
                pass(12, $sformatf("AES DONE (after %0d poll(s)); BLOCKS_DONE=1", n));
            end
        end

        // Step 13 — SYSTEM_CONTROL (MEM_SEL_AES=0, PLL_ENABLE=1, div=PLL_DIV)
        spi_write(ADDR_SYS_CTRL, sys_ctrl_word(pll_div, 1'b1, 1'b0));
        pass(13, "Write SYSTEM_CONTROL (MEM_SEL_AES=0)");

        // Step 14 — Lê ciphertext e compara
        begin
            logic ok = 1'b1;
            logic [31:0] w0, w1, w2, w3;
            ext_mem_read(10'd0, w0);
            ext_mem_read(10'd1, w1);
            ext_mem_read(10'd2, w2);
            ext_mem_read(10'd3, w3);
            if (w0 !== CT[127:96]) begin
                $display("       mem[0] = %08h, expected %08h", w0, CT[127:96]); ok = 0; end
            if (w1 !== CT[ 95:64]) begin
                $display("       mem[1] = %08h, expected %08h", w1, CT[ 95:64]); ok = 0; end
            if (w2 !== CT[ 63:32]) begin
                $display("       mem[2] = %08h, expected %08h", w2, CT[ 63:32]); ok = 0; end
            if (w3 !== CT[ 31: 0]) begin
                $display("       mem[3] = %08h, expected %08h", w3, CT[ 31: 0]); ok = 0; end
            if (ok) pass(14, "Read ciphertext from memory (matches FIPS-197)");
            else    fail(14, "Ciphertext mismatch");
        end

        // Sumário
        $display("\n=================================================");
        $display(" PLL_DIV=÷%0d  phase_offset=%0d", pll_div, phase_offset);
        if (errors == 0) $display(" RESULTADO: 14/14 PASS");
        else             $display(" RESULTADO: %0d step(s) FAILED", errors);
        $display("=================================================");
        if (errors == 0) $display("=== ALL PASS ===");
        else             $display("=== FAIL (%0d) ===", errors);
        $finish;
    end

    // Timeout global
    initial begin
        #500_000;
        $error("TIMEOUT GLOBAL");
        $finish;
    end

endmodule

`default_nettype wire