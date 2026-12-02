// =============================================================================
// minisoc_sys_reset_tb.sv — unit TB da Issue 3 (Semana 7).
//
// Verifica a sequência §4.2 em isolamento, com SYS_RST_CYCLES parametrizado
// para 4 (rápido). Cobre:
//
//   T1: rst_n=0 (pll_locked=0)         → sys_rst_n=0 (asserção assíncrona)
//   T2: rst_n=1, pll_locked=0          → sys_rst_n=0 (PLL não liberou)
//   T3: pll_locked=1, SYS_RST_CYCLES-1 → sys_rst_n=0 (contagem em curso)
//   T4: pll_locked=1, SYS_RST_CYCLES   → sys_rst_n=1 (deassert síncrono)
//   T5: pll_locked cai                 → sys_rst_n=0 assíncrono
//   T6: re-lock                        → sequência §4.2 repete
//   T7: rst_n cai                      → sys_rst_n=0 assíncrono
//
// Nota sobre T1/T2:
//   Com pll_locked=0, sys_clk está GATED (fica em 0). Esperar por
//   @(posedge sys_clk) nesses casos trava o TB para sempre. Por isso
//   T1/T2 usam delay fixo (#20) — a asserção de reset é assíncrona e não
//   depende de borda de clock para ser observada.
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module minisoc_sys_reset_tb;

    localparam int SYS_RST_CYCLES_TB = 4;

    logic pll_locked = 1'b0;
    logic rst_n      = 1'b0;
    logic sys_rst_n;

    // Clock gated:
    //   - clk_ref toggla sempre (a partir de t=0, bordas a cada 5 ns).
    //   - sys_clk = pll_locked & clk_ref (wire combinacional).
    //   - Separar clk_ref de sys_clk elimina a race entre a atribuição
    //     de pll_locked no initial e o #5 do driver de clock.
    logic clk_ref = 1'b0;
    always #5 clk_ref = ~clk_ref;
    wire  sys_clk = pll_locked & clk_ref;

    int errors = 0;

    minisoc_sys_reset #(
        .SYS_RST_CYCLES (SYS_RST_CYCLES_TB)
    ) u_dut (
        .sys_clk    (sys_clk),
        .pll_locked (pll_locked),
        .rst_n      (rst_n),
        .sys_rst_n  (sys_rst_n)
    );

    // Checa sys_rst_n após um delta de settle (1 ns).
    task automatic expect_rst(input logic expected, input string msg);
        #1;
        if (sys_rst_n !== expected) begin
            $error("[%s] sys_rst_n=%b, expected %b", msg, sys_rst_n, expected);
            errors++;
        end else $display("[PASS] %s", msg);
    endtask

    initial begin
        $display("=== minisoc_sys_reset TB (Issue 3, SYS_RST_CYCLES=%0d) ===",
                 SYS_RST_CYCLES_TB);

        // ------------------------------------------------------------------
        // T1: reset global
        // ------------------------------------------------------------------
        rst_n = 1'b0; pll_locked = 1'b0;
        #20;   // sys_clk está gated (pll_locked=0) — usar delay fixo
        expect_rst(1'b0, "T1: rst_n=0, pll_locked=0 → sys_rst_n=0");

        // ------------------------------------------------------------------
        // T2: PLL ainda não liberou
        // ------------------------------------------------------------------
        rst_n = 1'b1;
        #20;   // idem: sys_clk ainda não toggla
        expect_rst(1'b0, "T2: rst_n=1, pll_locked=0 → sys_rst_n=0");

        // ------------------------------------------------------------------
        // T3: PLL liberou, contagem em curso (SYS_RST_CYCLES-1 ciclos)
        // ------------------------------------------------------------------
        pll_locked = 1'b1;
        repeat (SYS_RST_CYCLES_TB - 1) @(posedge sys_clk);
        expect_rst(1'b0,
            $sformatf("T3: after %0d sys_clk cycles → sys_rst_n=0",
                      SYS_RST_CYCLES_TB - 1));

        // ------------------------------------------------------------------
        // T4: deassert síncrono no ciclo SYS_RST_CYCLES
        // ------------------------------------------------------------------
        @(posedge sys_clk);
        expect_rst(1'b1,
            $sformatf("T4: after %0d sys_clk cycles → sys_rst_n=1",
                      SYS_RST_CYCLES_TB));

        // ------------------------------------------------------------------
        // T5: pll_locked cai → assert assíncrono
        // ------------------------------------------------------------------
        #2; pll_locked = 1'b0;
        #1;
        expect_rst(1'b0, "T5: pll_locked fell → sys_rst_n=0 (async)");

        // ------------------------------------------------------------------
        // T6: re-lock → sequência §4.2 repete
        // ------------------------------------------------------------------
        pll_locked = 1'b1;
        repeat (SYS_RST_CYCLES_TB - 1) @(posedge sys_clk);
        expect_rst(1'b0, "T6a: re-lock, SYS_RST_CYCLES-1 → sys_rst_n=0");
        @(posedge sys_clk);
        expect_rst(1'b1, "T6b: re-lock, SYS_RST_CYCLES  → sys_rst_n=1");

        // ------------------------------------------------------------------
        // T7: rst_n cai → assert assíncrono
        // ------------------------------------------------------------------
        #2; rst_n = 1'b0;
        #1;
        expect_rst(1'b0, "T7: rst_n fell → sys_rst_n=0 (async)");

        // ------------------------------------------------------------------
        if (errors == 0) $display("=== ALL PASS ===");
        else             $display("=== FAIL: %0d error(s) ===", errors);
        $finish;
    end

    initial begin
        #100_000;
        $error("TIMEOUT");
        $finish;
    end

endmodule

`default_nettype wire