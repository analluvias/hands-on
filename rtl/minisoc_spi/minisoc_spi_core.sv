// =============================================================================
// minisoc_spi_core.sv — versão Issue 6 (Semana 7)
//
// Mudanças vs. versão anterior:
//   V-1: novo output cmd_start_toggle (toggle em clk). O output cmd_start
//        (pulse) é mantido para compatibilidade com spi_core_tb / spi_tb.
//   V-2: 2FF por bit em status_busy/done/error/blocks_done (entrada).
//        Esses sinais vêm de minisoc_aes_top (sys_clk) e agora são
//        sincronizados para clk antes de entrar no register bank.
//   V-4: SVA de contrato — mem_sel_aes só muda com AES idle.
//
// O módulo NÃO sabe que os sinais vêm de outro domínio; apenas aplica
// o sincronizador clássico nos inputs. Isso mantém a interface externa
// estável.
// =============================================================================

module minisoc_spi_core (
    input  logic         clk,
    input  logic         rst_n,

    // RX (domínio spi_sclk)
    input  logic [39:0]  frame_data,
    input  logic         frame_valid_toggle,

    // Status externos (chegam do domínio sys_clk; sincronizados aqui)
    input  logic         status_busy,
    input  logic         status_done,
    input  logic         status_error,
    input  logic [8:0]   status_blocks_done,
    input  logic         pll_locked,

    // Config para o AES engine (raw, clk domain)
    output logic [127:0] cfg_key,
    output logic [127:0] cfg_iv,
    output logic [63:0]  cfg_counter,
    output logic [8:0]   cfg_num_blocks,
    output logic [2:0]   cfg_mode,
    output logic         cfg_decrypt,

    // --- START: pulse (compat) e toggle (CDC) -----------------------------
    output logic         cmd_start,          // pulse de 1 clk (mantido p/ TBs)
    output logic         cmd_start_toggle,   // toggle (CDC-safe)

    // Para o MISO TX (Issue 4)
    output logic [31:0]  read_data,

    // --- Saídas para o PLL e o Memory Mux --------------------------------
    output logic         pll_enable,
    output logic [1:0]   pll_div_sel,
    output logic         mem_sel_aes
);

    // =========================================================================
    // 1. CDC: 2FF + edge detect em frame_valid_toggle
    // =========================================================================
    (* async_reg = "true" *) logic ff1, ff2;
    logic ff3;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ff1 <= 1'b0;
            ff2 <= 1'b0;
            ff3 <= 1'b0;
        end else begin
            ff1 <= frame_valid_toggle;
            ff2 <= ff1;
            ff3 <= ff2;
        end
    end

    wire frame_pulse = ff2 ^ ff3;

    // =========================================================================
    // 2. V-2: sincronização de status_* (sys_clk → clk)
    //
    // 2FF por bit. Os sinais são quasi-estáticos:
    //   status_done/error: sticky, transições isoladas
    //   status_busy:      0→1 no START, 1→0 no DONE
    //   status_blocks_done: incrementa com ≥ 10 rounds entre passos
    // =========================================================================
    (* async_reg = "true" *) logic       sbusy_s1, sdone_s1, serr_s1;
    (* async_reg = "true" *) logic [8:0] sbd_s1;

    logic        sbusy_s2, sdone_s2, serr_s2;
    logic [8:0]  sbd_s2;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sbusy_s1 <= 1'b0;  sbusy_s2 <= 1'b0;
            sdone_s1 <= 1'b0;  sdone_s2 <= 1'b0;
            serr_s1  <= 1'b0;  serr_s2  <= 1'b0;
            sbd_s1   <= 9'd0;  sbd_s2   <= 9'd0;
        end else begin
            sbusy_s1 <= status_busy;         sbusy_s2 <= sbusy_s1;
            sdone_s1 <= status_done;         sdone_s2 <= sdone_s1;
            serr_s1  <= status_error;        serr_s2  <= serr_s1;
            sbd_s1   <= status_blocks_done;  sbd_s2   <= sbd_s1;
        end
    end

    // =========================================================================
    // 3. Decode (frame_data DIRETO — quasi-estático, coberto pelo 2FF de
    //    frame_valid_toggle)
    // =========================================================================
    wire        rwb   = frame_data[39];
    wire [5:0]  addr  = frame_data[38:33];
    wire [31:0] wdata = frame_data[31:0];

    // =========================================================================
    // 4. Register bank
    // =========================================================================
    logic [127:0] key_q;
    logic [127:0] iv_q;
    logic [63:0]  counter_q;
    logic [8:0]   num_blocks_q;
    logic         decrypt_q;
    logic [2:0]   mode_q;
    logic         mem_sel_aes_q;
    logic         pll_enable_q;
    logic [1:0]   pll_div_sel_q;

    localparam logic [5:0] ADDR_KEY0       = 6'h00;
    localparam logic [5:0] ADDR_KEY1       = 6'h01;
    localparam logic [5:0] ADDR_KEY2       = 6'h02;
    localparam logic [5:0] ADDR_KEY3       = 6'h03;
    localparam logic [5:0] ADDR_IV0        = 6'h04;
    localparam logic [5:0] ADDR_IV1        = 6'h05;
    localparam logic [5:0] ADDR_IV2        = 6'h06;
    localparam logic [5:0] ADDR_IV3        = 6'h07;
    localparam logic [5:0] ADDR_CTR_HI     = 6'h08;
    localparam logic [5:0] ADDR_CTR_LO     = 6'h09;
    localparam logic [5:0] ADDR_NUM_BLOCKS = 6'h0A;
    localparam logic [5:0] ADDR_AES_CTRL   = 6'h0B;
    localparam logic [5:0] ADDR_AES_STAT   = 6'h0C;
    localparam logic [5:0] ADDR_VERSION    = 6'h0D;
    localparam logic [5:0] ADDR_SYS_CTRL   = 6'h0E;
    localparam logic [5:0] ADDR_SYS_STAT   = 6'h0F;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            key_q         <= 128'd0;
            iv_q          <= 128'd0;
            counter_q     <= 64'd0;
            num_blocks_q  <= 9'd0;
            decrypt_q     <= 1'b0;
            mode_q        <= 3'd0;
            mem_sel_aes_q <= 1'b0;
            pll_enable_q  <= 1'b0;
            pll_div_sel_q <= 2'd0;
        end else if (frame_pulse && !rwb) begin
            case (addr)
                ADDR_KEY0:       key_q[127:96]    <= wdata;
                ADDR_KEY1:       key_q[95:64]     <= wdata;
                ADDR_KEY2:       key_q[63:32]     <= wdata;
                ADDR_KEY3:       key_q[31:0]      <= wdata;
                ADDR_IV0:        iv_q[127:96]     <= wdata;
                ADDR_IV1:        iv_q[95:64]      <= wdata;
                ADDR_IV2:        iv_q[63:32]      <= wdata;
                ADDR_IV3:        iv_q[31:0]       <= wdata;
                ADDR_CTR_HI:     counter_q[63:32] <= wdata;
                ADDR_CTR_LO:     counter_q[31:0]  <= wdata;
                ADDR_NUM_BLOCKS: num_blocks_q     <= wdata[8:0];
                ADDR_AES_CTRL: begin
                    decrypt_q <= wdata[1];
                    mode_q    <= wdata[4:2];
                    // wdata[0] (START) NÃO armazena
                end
                ADDR_SYS_CTRL: begin
                    mem_sel_aes_q <= wdata[0];
                    pll_enable_q  <= wdata[1];
                    pll_div_sel_q <= wdata[3:2];
                end
                default: ;
            endcase
        end
    end

    // =========================================================================
    // 5. cmd_start (pulse, compat) e cmd_start_toggle (CDC)
    // =========================================================================
    logic cmd_start_q;
    logic cmd_start_toggle_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_start_q        <= 1'b0;
            cmd_start_toggle_q <= 1'b0;
        end else begin
            cmd_start_q <= 1'b0;
            if (frame_pulse && !rwb && (addr == ADDR_AES_CTRL) && wdata[0]) begin
                cmd_start_q        <= 1'b1;
                cmd_start_toggle_q <= ~cmd_start_toggle_q;
            end
        end
    end

    assign cmd_start        = cmd_start_q;
    assign cmd_start_toggle = cmd_start_toggle_q;

    // =========================================================================
    // 6. Leitura — usa status_* JÁ SINCRONIZADOS (V-2)
    // =========================================================================
    logic [31:0] read_data_q;

    wire [31:0] aes_status_word = {
        20'd0,
        sbd_s2,        // [11:3]  ← sincronizado
        serr_s2,       // [2]     ← sincronizado
        sdone_s2,      // [1]     ← sincronizado
        sbusy_s2       // [0]     ← sincronizado
    };

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            read_data_q <= 32'd0;
        end else if (frame_pulse && rwb) begin
            case (addr)
                ADDR_KEY0:       read_data_q <= key_q[127:96];
                ADDR_KEY1:       read_data_q <= key_q[95:64];
                ADDR_KEY2:       read_data_q <= key_q[63:32];
                ADDR_KEY3:       read_data_q <= key_q[31:0];
                ADDR_IV0:        read_data_q <= iv_q[127:96];
                ADDR_IV1:        read_data_q <= iv_q[95:64];
                ADDR_IV2:        read_data_q <= iv_q[63:32];
                ADDR_IV3:        read_data_q <= iv_q[31:0];
                ADDR_CTR_HI:     read_data_q <= counter_q[63:32];
                ADDR_CTR_LO:     read_data_q <= counter_q[31:0];
                ADDR_NUM_BLOCKS: read_data_q <= {23'd0, num_blocks_q};
                ADDR_AES_CTRL:   read_data_q <= {27'd0, mode_q, decrypt_q, 1'b0};
                ADDR_AES_STAT:   read_data_q <= aes_status_word;
                ADDR_VERSION:    read_data_q <= 32'h0000_0001;
                ADDR_SYS_CTRL:   read_data_q <= {28'd0, pll_div_sel_q, pll_enable_q, mem_sel_aes_q};
                ADDR_SYS_STAT:   read_data_q <= {31'd0, pll_locked};
                default: ;
            endcase
        end
    end

    assign read_data = read_data_q;

    // =========================================================================
    // 7. Saídas
    // =========================================================================
    assign cfg_key        = key_q;
    assign cfg_iv         = iv_q;
    assign cfg_counter    = counter_q;
    assign cfg_num_blocks = num_blocks_q;
    assign cfg_mode       = mode_q;
    assign cfg_decrypt    = decrypt_q;
    assign pll_enable     = pll_enable_q;
    assign pll_div_sel    = pll_div_sel_q;
    assign mem_sel_aes    = mem_sel_aes_q;

    // =========================================================================
    // 8. V-4: SVA de contrato — mem_sel_aes só muda com AES idle (§7.2)
    // =========================================================================
    // synthesis translate_off
    property p_sel_change_aes_idle;
        @(posedge clk) $changed(mem_sel_aes_q) |-> !sbusy_s2;
    endproperty
    ap_sel_change_aes_idle: assert property (p_sel_change_aes_idle)
        else $error("[CDC-SVA] mem_sel_aes changed while AES busy");
    // synthesis translate_on

endmodule