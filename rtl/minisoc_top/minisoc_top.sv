// =============================================================================
// minisoc_top.sv
//
// Top-level do MiniSoC AES (Issue 2, Semana 7).
//
// Instancia e interliga os 4 blocos do SoC:
//   1) minisoc_pll_mock  — PLL (gera sys_clk gated por pll_locked)
//   2) minisoc_spi       — front-end SPI + register bank (config/status)
//   3) minisoc_aes_top   — motor AES (roda em sys_clk)
//   4) minisoc_mem_mux   — mux de ownership (Issue 1, Semana 7)
//      + minisoc_memory  — memória single-port (mock hoje / SRAM real amanhã)
//
// Interligações principais:
//   - SPI (clk always-on) escreve cfg_* e pulsa cmd_start para o AES
//   - SPI escreve pll_enable / pll_div_sel; lê pll_locked
//   - SPI escreve mem_sel_aes → sel do mem_mux
//   - AES (sys_clk) lê cfg_*, devolve status_*, acessa memória via m1 do mux
//   - MEMORY DATA (mem_clk) acessa memória via m0 do mux
//
// Portas de topo: SOMENTE as de §3 do Block Guide.
//   CLK        : clk
//   RESET      : rst_n
//   SPI IF     : spi_sclk, spi_cs_n, spi_mosi, spi_miso
//   MEMORY DATA: mem_clk, mem_i_data, mem_i_wr_en, mem_i_addr, mem_o_data
//
// Nenhuma porta de debug é exposta.
//
// Nota de reset:
//   Esta issue roteia rst_n diretamente para os blocos. A SEQUÊNCIA de
//   reset fina (domínio do sistema mantido em reset até o PLL liberar +
//   N ciclos da §4.2) é a Issue 3 e será adicionada em cima deste top.
//   Em reset: PLL fica locked=0 → sys_clk=0; AES (async reset) fica em
//   IDLE; SPI (async reset) zera cfg_*, cmd_start, pll_enable, mem_sel_aes;
//   mem_mux fica sel=0 → mem_clk; mem_o_data pode ser X (memória sem reset,
//   §7.3 — esperado e conforme o Block Guide).
// =============================================================================

`default_nettype none

module minisoc_top (
    // ----- CLK -----------------------------------------------------------
    input  logic         clk,            // referência always-on (100 MHz nominal)

    // ----- RESET ---------------------------------------------------------
    input  logic         rst_n,          // async, ativo baixo

    // ----- SPI IF (§3) ---------------------------------------------------
    input  logic         spi_sclk,
    input  logic         spi_cs_n,
    input  logic         spi_mosi,
    output logic         spi_miso,

    // ----- MEMORY DATA (§3) ----------------------------------------------
    input  logic         mem_clk,        // até 200 MHz
    input  logic [31:0]  mem_i_data,
    input  logic         mem_i_wr_en,
    input  logic [9:0]   mem_i_addr,
    output logic [31:0]  mem_o_data
);

    // -------------------------------------------------------------------------
    // PLL
    // -------------------------------------------------------------------------
    logic         pll_locked;
    logic         sys_clk;
    logic         pll_enable;
    logic [1:0]   pll_div_sel;

    // -------------------------------------------------------------------------
    // Ownership
    // -------------------------------------------------------------------------
    logic         mem_sel_aes;

    // -------------------------------------------------------------------------
    // SPI → AES (config + START)
    // -------------------------------------------------------------------------
    logic [127:0] cfg_key;
    logic [127:0] cfg_iv;
    logic [63:0]  cfg_counter;
    logic [8:0]   cfg_num_blocks;
    logic [2:0]   cfg_mode;
    logic         cfg_decrypt;
    logic         cmd_start;

    // -------------------------------------------------------------------------
    // AES → SPI (status)
    // -------------------------------------------------------------------------
    logic         status_busy;
    logic         status_done;
    logic         status_error;
    logic [8:0]   status_blocks_done;

    // -------------------------------------------------------------------------
    // AES ↔ mem_mux (m1)
    // -------------------------------------------------------------------------
    logic [9:0]   aes_mem_addr;
    logic [31:0]  aes_mem_wdata;
    logic         aes_mem_wr_en;
    logic [31:0]  aes_mem_rdata;

    // -------------------------------------------------------------------------
    // mem_mux ↔ memória (lado "memória", genérico)
    // -------------------------------------------------------------------------
    logic         memif_clk;
    logic [9:0]   memif_addr;
    logic [31:0]  memif_wdata;
    logic         memif_wr_en;
    logic [31:0]  memif_rdata;

    // -------------------------------------------------------------------------
    // Debug do SPI (não exposto no topo — §3)
    // -------------------------------------------------------------------------
    logic [31:0]  version_dbg_unused;

    // =========================================================================
    // 1) PLL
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
    // 2) SPI (front-end + config/status register bank)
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
    // 3) AES engine (roda em sys_clk — PLL locked)
    // =========================================================================
    minisoc_aes_top u_aes (
        .clk                (sys_clk),
        .rst_n              (rst_n),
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
    // 4a) Memory MUX (ownership externo)
    // =========================================================================
    minisoc_mem_mux #(
        .ADDR_W (10),
        .DATA_W (32)
    ) u_mem_mux (
        // Mestre 0: MEMORY DATA (externo)
        .m0_clk    (mem_clk),
        .m0_addr   (mem_i_addr),
        .m0_wdata  (mem_i_data),
        .m0_wr_en  (mem_i_wr_en),
        .m0_rdata  (mem_o_data),
        // Mestre 1: AES engine
        .m1_clk    (sys_clk),
        .m1_addr   (aes_mem_addr),
        .m1_wdata  (aes_mem_wdata),
        .m1_wr_en  (aes_mem_wr_en),
        .m1_rdata  (aes_mem_rdata),
        // Ownership
        .sel       (mem_sel_aes),
        // Lado memória
        .mem_clk   (memif_clk),
        .mem_addr  (memif_addr),
        .mem_wdata (memif_wdata),
        .mem_wr_en (memif_wr_en),
        .mem_rdata (memif_rdata)
    );

    // =========================================================================
    // 4b) Memória single-port (mock; plugável por SRAM real sem tocar no top)
    // =========================================================================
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