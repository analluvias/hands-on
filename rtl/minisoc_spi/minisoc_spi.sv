// =============================================================================
// minisoc_spi.sv — versão Issue 6 (Semana 7)
//
// Mudança: expõe cmd_start_toggle (novo, CDC) além de cmd_start (pulse,
// compat). TBs antigos do SPI continuam funcionando sem alteração.
// =============================================================================

module minisoc_spi (
    input  logic         spi_sclk,
    input  logic         spi_cs_n,
    input  logic         spi_mosi,
    output logic         spi_miso,

    input  logic         clk,
    input  logic         rst_n,

    input  logic         status_busy,
    input  logic         status_done,
    input  logic         status_error,
    input  logic [8:0]   status_blocks_done,
    input  logic         pll_locked,

    output logic [127:0] cfg_key,
    output logic [127:0] cfg_iv,
    output logic [63:0]  cfg_counter,
    output logic [8:0]   cfg_num_blocks,
    output logic [2:0]   cfg_mode,
    output logic         cfg_decrypt,

    // START: pulse (compat) e toggle (CDC)
    output logic         cmd_start,
    output logic         cmd_start_toggle,

    output logic [31:0]  version_dbg,

    output logic         pll_enable,
    output logic [1:0]   pll_div_sel,
    output logic         mem_sel_aes
);

    logic [39:0] frame_data;
    logic        frame_valid_toggle;
    logic [31:0] read_data;

    minisoc_spi_rx u_rx (
        .spi_sclk           (spi_sclk),
        .spi_cs_n           (spi_cs_n),
        .spi_mosi           (spi_mosi),
        .rst_n              (rst_n),
        .frame_data         (frame_data),
        .frame_valid_toggle (frame_valid_toggle)
    );

    minisoc_spi_core u_core (
        .clk                 (clk),
        .rst_n               (rst_n),
        .frame_data          (frame_data),
        .frame_valid_toggle  (frame_valid_toggle),
        .status_busy         (status_busy),
        .status_done         (status_done),
        .status_error        (status_error),
        .status_blocks_done  (status_blocks_done),
        .pll_locked          (pll_locked),
        .cfg_key             (cfg_key),
        .cfg_iv              (cfg_iv),
        .cfg_counter         (cfg_counter),
        .cfg_num_blocks      (cfg_num_blocks),
        .cfg_mode            (cfg_mode),
        .cfg_decrypt         (cfg_decrypt),
        .cmd_start           (cmd_start),
        .cmd_start_toggle    (cmd_start_toggle),
        .read_data           (read_data),
        .pll_enable          (pll_enable),
        .pll_div_sel         (pll_div_sel),
        .mem_sel_aes         (mem_sel_aes)
    );

    minisoc_spi_tx u_tx (
        .spi_sclk  (spi_sclk),
        .spi_cs_n  (spi_cs_n),
        .rst_n     (rst_n),
        .read_data (read_data),
        .spi_miso  (spi_miso)
    );

    localparam logic [31:0] VERSION_CONST = 32'h0000_0001;
    assign version_dbg = VERSION_CONST;

endmodule