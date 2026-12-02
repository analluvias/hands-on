// =============================================================================
// minisoc_top.sv — versão Issue 3 (Semana 7)
// =============================================================================

`default_nettype none

module minisoc_top (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         spi_sclk,
    input  logic         spi_cs_n,
    input  logic         spi_mosi,
    output logic         spi_miso,
    input  logic         mem_clk,
    input  logic [31:0]  mem_i_data,
    input  logic         mem_i_wr_en,
    input  logic [9:0]   mem_i_addr,
    output logic [31:0]  mem_o_data
);

    logic         pll_locked;
    logic         sys_clk;
    logic         pll_enable;
    logic [1:0]   pll_div_sel;
    logic         mem_sel_aes;

    logic [127:0] cfg_key;
    logic [127:0] cfg_iv;
    logic [63:0]  cfg_counter;
    logic [8:0]   cfg_num_blocks;
    logic [2:0]   cfg_mode;
    logic         cfg_decrypt;
    logic         cmd_start;

    logic         status_busy;
    logic         status_done;
    logic         status_error;
    logic [8:0]   status_blocks_done;

    logic [9:0]   aes_mem_addr;
    logic [31:0]  aes_mem_wdata;
    logic         aes_mem_wr_en;
    logic [31:0]  aes_mem_rdata;

    logic         memif_clk;
    logic [9:0]   memif_addr;
    logic [31:0]  memif_wdata;
    logic         memif_wr_en;
    logic [31:0]  memif_rdata;

    logic [31:0]  version_dbg_unused;

    // [ISSUE 3] Reset do domínio do sistema (AES). Sai de reset apenas
    // quando pll_locked=1 + SYS_RST_CYCLES ciclos de sys_clk (§4.2).
    logic         sys_rst_n;

    // =========================================================================
    // PLL
    // =========================================================================
    minisoc_pll_mock u_pll (
        .clk         (clk),
        .rst_n       (rst_n),
        .pll_enable  (pll_enable),
        .pll_div_sel (pll_div_sel),
        .pll_locked  (pll_locked),
        .sys_clk     (sys_clk)
    );

    // =========================================================================
    // [ISSUE 3] Reset sequencer do domínio do sistema (§4.2)
    //
    // SYS_RST_CYCLES = N da §4.2. Ajustar o parâmetro ao valor do Block Guide.
    // =========================================================================
    minisoc_sys_reset #(
        .SYS_RST_CYCLES (32)
    ) u_sys_reset (
        .sys_clk    (sys_clk),
        .pll_locked (pll_locked),
        .rst_n      (rst_n),
        .sys_rst_n  (sys_rst_n)
    );

    // =========================================================================
    // SPI
    // =========================================================================
    minisoc_spi u_spi (
        .spi_sclk           (spi_sclk),
        .spi_cs_n           (spi_cs_n),
        .spi_mosi           (spi_mosi),
        .spi_miso           (spi_miso),
        .clk                (clk),
        .rst_n              (rst_n),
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
        .version_dbg        (version_dbg_unused),
        .pll_enable         (pll_enable),
        .pll_div_sel        (pll_div_sel),
        .mem_sel_aes        (mem_sel_aes)
    );

    // =========================================================================
    // AES — NOTA: rst_n agora é sys_rst_n (não o global)
    // =========================================================================
    minisoc_aes_top u_aes (
        .clk                (sys_clk),
        .rst_n              (sys_rst_n),   // [ISSUE 3] era rst_n
        .cfg_key            (cfg_key),
        .cfg_iv             (cfg_iv),
        .cfg_counter        (cfg_counter),
        .cfg_num_blocks     (cfg_num_blocks),
        .cfg_mode           (cfg_mode),
        .cfg_decrypt        (cfg_decrypt),
        .cmd_start          (cmd_start),
        .status_busy        (status_busy),
        .status_done        (status_done),
        .status_error       (status_error),
        .status_blocks_done (status_blocks_done),
        .mem_addr           (aes_mem_addr),
        .mem_wdata          (aes_mem_wdata),
        .mem_wr_en          (aes_mem_wr_en),
        .mem_rdata          (aes_mem_rdata)
    );

    // =========================================================================
    // Mux de ownership + memória (Issue 1)
    // =========================================================================
    minisoc_mem_mux #(
        .ADDR_W (10),
        .DATA_W (32)
    ) u_mem_mux (
        .m0_clk    (mem_clk),
        .m0_addr   (mem_i_addr),
        .m0_wdata  (mem_i_data),
        .m0_wr_en  (mem_i_wr_en),
        .m0_rdata  (mem_o_data),
        .m1_clk    (sys_clk),
        .m1_addr   (aes_mem_addr),
        .m1_wdata  (aes_mem_wdata),
        .m1_wr_en  (aes_mem_wr_en),
        .m1_rdata  (aes_mem_rdata),
        .sel       (mem_sel_aes),
        .mem_clk   (memif_clk),
        .mem_addr  (memif_addr),
        .mem_wdata (memif_wdata),
        .mem_wr_en (memif_wr_en),
        .mem_rdata (memif_rdata)
    );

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

endmodule

`default_nettype wire