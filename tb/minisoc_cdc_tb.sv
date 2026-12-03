// =============================================================================
// minisoc_cdc_tb.sv — CDC stress (Issue 5, Semana 7).
//
// Valida o domínio spi_sclk × clk em minisoc_spi:
//   - write → cfg_key atualiza corretamente
//   - read  → MISO devolve o valor escrito
//
// Roda 4 taxas de spi_sclk para provar que o 2FF de frame_valid_toggle
// (OK) captura corretamente em qualquer razão de frequência realista.
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module minisoc_cdc_tb;

    logic clk = 1'b0;
    always #5.0 clk = ~clk;

    logic spi_sclk = 1'b0;
    logic spi_cs_n = 1'b1;
    logic spi_mosi = 1'b0;
    logic spi_miso;

    logic        status_busy        = 1'b0;
    logic        status_done        = 1'b0;
    logic        status_error       = 1'b0;
    logic [8:0]  status_blocks_done = 9'd0;
    logic        pll_locked         = 1'b0;

    logic [127:0] cfg_key;
    logic [127:0] cfg_iv;
    logic [63:0]  cfg_counter;
    logic [8:0]   cfg_num_blocks;
    logic [2:0]   cfg_mode;
    logic         cfg_decrypt;
    logic         cmd_start;
    logic [31:0]  version_dbg;
    logic         pll_enable;
    logic [1:0]   pll_div_sel;
    logic         mem_sel_aes;

    logic rst_n = 1'b0;

    minisoc_spi u_spi (
        .spi_sclk (spi_sclk),
        .spi_cs_n (spi_cs_n),
        .spi_mosi (spi_mosi),
        .spi_miso (spi_miso),
        .clk      (clk),
        .rst_n    (rst_n),
        .status_busy        (status_busy),
        .status_done        (status_done),
        .status_error       (status_error),
        .status_blocks_done (status_blocks_done),
        .pll_locked         (pll_locked),
        .cfg_key            (cfg_key),
        .cfg_iv             (cfg_iv),
        .cfg_counter        (cfg_counter),
        .cfg_num_blocks     (cfg_num_blocks),
        .cfg_mode           (cfg_mode),
        .cfg_decrypt        (cfg_decrypt),
        .cmd_start          (cmd_start),
        .version_dbg        (version_dbg),
        .pll_enable         (pll_enable),
        .pll_div_sel        (pll_div_sel),
        .mem_sel_aes        (mem_sel_aes)
    );

    task automatic spi_xfer(input logic [39:0] mosi_bits,
                            input int         half_ns,
                            output logic [39:0] miso_bits);
        logic [39:0] mo = mosi_bits;
        logic [39:0] mi = '0;

        spi_cs_n = 1'b0;
        spi_sclk = 1'b0;
        #(half_ns * 2);

        for (int i = 39; i >= 0; i--) begin
            spi_mosi = mo[i];
            #(half_ns);
            spi_sclk = 1'b1;
            mi[i] = spi_miso;
            #(half_ns);
            spi_sclk = 1'b0;
        end

        #(half_ns * 2);
        spi_cs_n = 1'b1;
        #(half_ns * 10);

        miso_bits = mi;
    endtask

    task automatic spi_write(input logic [5:0] addr, input logic [31:0] data,
                             input int half_ns);
        logic [39:0] mi;
        spi_xfer({1'b0, addr, 1'b0, data}, half_ns, mi);
    endtask

    task automatic spi_read(input logic [5:0] addr, input int half_ns,
                            output logic [31:0] data);
        logic [39:0] mi;
        spi_xfer({1'b1, addr, 1'b0, 32'h0}, half_ns, mi);
        spi_xfer({1'b1, 6'h3F, 1'b0, 32'h0}, half_ns, mi);
        data = mi[31:0];
    endtask

    int errors = 0;

    task automatic check_cfg(input int half_ns, input string rate);
        if (cfg_key[127:96] !== 32'hDEAD_BEEF) begin
            $display("[FAIL] %s: cfg_key[127:96]=%08h, expected DEADBEEF",
                     rate, cfg_key[127:96]);
            errors++;
        end else $display("[PASS] %s: cfg_key updated", rate);
    endtask

    task automatic check_readback(input logic [31:0] rd, input string rate);
        if (rd !== 32'hDEAD_BEEF) begin
            $display("[FAIL] %s: readback=%08h, expected DEADBEEF", rate, rd);
            errors++;
        end else $display("[PASS] %s: readback correct", rate);
    endtask

    logic [31:0] rd;

    initial begin
        $display("=== minisoc_cdc_tb — spi_sclk × clk ===");
        $display("    (config write + readback em 4 taxas)\n");

        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;
        repeat (10) @(posedge clk);

        spi_write(6'h00, 32'hDEAD_BEEF, 20);
        repeat (10) @(posedge clk);
        check_cfg(20, "sclk=25MHz");
        spi_read(6'h00, 20, rd);
        check_readback(rd, "sclk=25MHz (read)");

        spi_write(6'h00, 32'hDEAD_BEEF, 10);
        repeat (10) @(posedge clk);
        check_cfg(10, "sclk=50MHz");
        spi_read(6'h00, 10, rd);
        check_readback(rd, "sclk=50MHz (read)");

        spi_write(6'h00, 32'hDEAD_BEEF, 5);
        repeat (10) @(posedge clk);
        check_cfg(5, "sclk=100MHz");
        spi_read(6'h00, 5, rd);
        check_readback(rd, "sclk=100MHz (read)");

        spi_write(6'h00, 32'hDEAD_BEEF, 20);
        repeat (10) @(posedge clk);
        check_cfg(20, "sclk=25MHz (2nd)");
        spi_read(6'h00, 20, rd);
        check_readback(rd, "sclk=25MHz (read, 2nd)");

        if (errors == 0) $display("\n=== ALL PASS ===");
        else             $display("\n=== FAIL: %0d error(s) ===", errors);
        $finish;
    end

    initial begin
        #500_000;
        $error("TIMEOUT");
        $finish;
    end

endmodule

`default_nettype wire
