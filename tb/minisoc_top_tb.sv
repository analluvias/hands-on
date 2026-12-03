// =============================================================================
// minisoc_top_tb.sv
//
// Smoke test do minisoc_top (Issue 2, Semana 7).
//
// Cobertura desta issue:
//   - Elaboração limpa do top com as 4 instâncias (PLL, SPI, AES, mem+mux)
//   - Em reset (rst_n=0): controle/status sem X e com valores esperados
//   - Após reset (rst_n=1, PLL ainda desabilitado): pll_locked = 0,
//     sys_clk = 0, mem_sel_aes = 0 (nenhuma saída de controle entra em X)
//
// NÃO cobre o fluxo funcional de 14 passos (§9) — esse é o escopo da Issue 4.
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module minisoc_top_tb;

    // ----- Clocks ----------------------------------------------------------
    logic clk     = 1'b0;
    logic mem_clk = 1'b0;
    always #5.0 clk     = ~clk;      // 100 MHz
    always #5.0 mem_clk = ~mem_clk;  // 100 MHz

    // ----- Reset -----------------------------------------------------------
    logic rst_n = 1'b0;

    // ----- SPI IF ----------------------------------------------------------
    logic spi_sclk = 1'b0;
    logic spi_cs_n = 1'b1;
    logic spi_mosi = 1'b0;
    logic spi_miso;

    // ----- MEMORY DATA -----------------------------------------------------
    logic [31:0] mem_i_data  = '0;
    logic        mem_i_wr_en = 1'b0;
    logic [9:0]  mem_i_addr  = '0;
    logic [31:0] mem_o_data;

    int errors = 0;

    // ----- DUT -------------------------------------------------------------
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
    // Checks
    // =========================================================================
    task automatic check_no_x_ctrl(input string phase);
        // Hierarchical access — verifica que nenhum sinal de controle/status
        // entrou em X. (mem_o_data pode ser X: memória sem reset, §7.3.)
        if ($isunknown(u_dut.pll_locked))         begin $error("[%s] pll_locked X", phase); errors++; end
        if ($isunknown(u_dut.sys_clk))            begin $error("[%s] sys_clk X", phase); errors++; end
        if ($isunknown(u_dut.mem_sel_aes))        begin $error("[%s] mem_sel_aes X", phase); errors++; end
        if ($isunknown(u_dut.pll_enable))         begin $error("[%s] pll_enable X", phase); errors++; end
        if ($isunknown(u_dut.status_busy))        begin $error("[%s] status_busy X", phase); errors++; end
        if ($isunknown(u_dut.status_done))        begin $error("[%s] status_done X", phase); errors++; end
        if ($isunknown(u_dut.status_error))       begin $error("[%s] status_error X", phase); errors++; end
        if ($isunknown(u_dut.status_blocks_done)) begin $error("[%s] status_blocks_done X", phase); errors++; end
        if ($isunknown(u_dut.cmd_start_toggle))   begin $error("[%s] cmd_start_toggle X", phase);   errors++; end
        if ($isunknown(u_dut.cfg_mode))           begin $error("[%s] cfg_mode X", phase); errors++; end
        if ($isunknown(u_dut.cfg_decrypt))        begin $error("[%s] cfg_decrypt X", phase); errors++; end
        if ($isunknown(u_dut.cfg_num_blocks))     begin $error("[%s] cfg_num_blocks X", phase); errors++; end
        if ($isunknown(u_dut.cfg_key))            begin $error("[%s] cfg_key X", phase); errors++; end
        if ($isunknown(u_dut.cfg_iv))             begin $error("[%s] cfg_iv X", phase); errors++; end
        if ($isunknown(u_dut.cfg_counter))        begin $error("[%s] cfg_counter X", phase); errors++; end
    endtask

    task automatic check_reset_values;
        if (u_dut.pll_locked         !== 1'b0) begin $error("pll_locked=%b, expected 0",         u_dut.pll_locked);         errors++; end
        if (u_dut.sys_clk            !== 1'b0) begin $error("sys_clk=%b, expected 0",             u_dut.sys_clk);            errors++; end
        if (u_dut.mem_sel_aes        !== 1'b0) begin $error("mem_sel_aes=%b, expected 0",         u_dut.mem_sel_aes);        errors++; end
        if (u_dut.pll_enable         !== 1'b0) begin $error("pll_enable=%b, expected 0",          u_dut.pll_enable);         errors++; end
        if (u_dut.status_busy        !== 1'b0) begin $error("status_busy=%b, expected 0",         u_dut.status_busy);        errors++; end
        if (u_dut.status_done        !== 1'b0) begin $error("status_done=%b, expected 0",         u_dut.status_done);        errors++; end
        if (u_dut.status_error       !== 1'b0) begin $error("status_error=%b, expected 0",        u_dut.status_error);       errors++; end
        if (u_dut.status_blocks_done !== 9'd0) begin $error("status_blocks_done=%0d, expected 0", u_dut.status_blocks_done); errors++; end
        if (u_dut.cmd_start_toggle   !== 1'b0) begin $error("cmd_start_toggle=%b, expected 0",    u_dut.cmd_start_toggle);   errors++; end
        if (u_dut.cfg_mode           !== 3'd0) begin $error("cfg_mode=%0d, expected 0",           u_dut.cfg_mode);           errors++; end
        if (u_dut.cfg_decrypt        !== 1'b0) begin $error("cfg_decrypt=%b, expected 0",         u_dut.cfg_decrypt);        errors++; end
        if (u_dut.cfg_num_blocks     !== 9'd0) begin $error("cfg_num_blocks=%0d, expected 0",     u_dut.cfg_num_blocks);     errors++; end
    endtask

    // =========================================================================
    // Sequência
    // =========================================================================
    initial begin
        $display("=== minisoc_top TB — Issue 2 smoke test ===");

        // --------------------------------------------------------------------
        // Fase 1: em reset
        // --------------------------------------------------------------------
        rst_n = 1'b0;
        repeat (20) @(posedge clk);

        check_no_x_ctrl("reset");
        check_reset_values();
        $display("[T1] Reset: controle/status limpos (sem X), pll_locked=0");

        // --------------------------------------------------------------------
        // Fase 2: sai do reset, PLL ainda desabilitado (pll_enable=0)
        //        O PLL NÃO deve lockar sem habilitação.
        // --------------------------------------------------------------------
        rst_n = 1'b1;
        repeat (300) @(posedge clk);

        check_no_x_ctrl("post-reset");

        if (u_dut.pll_locked !== 1'b0) begin
            $error("[T2] pll_locked rose without pll_enable");
            errors++;
        end else $display("[T2] PLL stays unlocked while pll_enable=0");

        if (u_dut.sys_clk !== 1'b0) begin
            $error("[T2] sys_clk toggling while unlocked");
            errors++;
        end else $display("[T2] sys_clk gated by pll_locked");

        if (u_dut.mem_sel_aes !== 1'b0) begin
            $error("[T2] mem_sel_aes != 0 (ownership should stay external)");
            errors++;
        end else $display("[T2] mem_sel_aes stays 0 (external owns memory)");


        // --------------------------------------------------------------------
        // T3 (Issue 3): reset sequencer do domínio do sistema
        // --------------------------------------------------------------------
        // Enquanto pll_locked=0, sys_rst_n deve permanecer em 0 (asserção
        // assíncrona). Isso confirma que o AES está em reset mesmo após
        // o reset global ser liberado.
        if (u_dut.sys_rst_n !== 1'b0) begin
            $error("[T3] sys_rst_n=%b, expected 0 while pll_locked=0",
                   u_dut.sys_rst_n);
            errors++;
        end else $display("[T3] sys_rst_n held low while pll_locked=0");

        // Conferir que o reset do AES é sys_rst_n (e não o global)
        if (u_dut.u_aes.rst_n !== u_dut.sys_rst_n) begin
            $error("[T3] AES rst_n not driven by sys_rst_n");
            errors++;
        end else $display("[T3] AES domain driven by sys_rst_n");


        // --------------------------------------------------------------------
        // Sumário
        // --------------------------------------------------------------------
        if (errors == 0) $display("=== ALL PASS ===");
        else             $display("=== FAIL: %0d error(s) ===", errors);
        $finish;
    end

    // Timeout
    initial begin
        #500_000;
        $error("TIMEOUT");
        $finish;
    end

endmodule

`default_nettype wire