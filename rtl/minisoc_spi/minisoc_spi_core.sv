// =============================================================================
// minisoc_spi_core.sv — versão Semana 8 (pipeline para timing em 2 GHz)
//
// Única mudança vs. S8-6: registra os campos do frame_data em um estágio
// intermediário antes do decode/escrita. Adiciona 1 ciclo (0.5 ns @ 2 GHz)
// de latência no register bank — invisível no protocolo SPI (25 MHz, ≥50 ns
// entre transações).
// =============================================================================

module minisoc_spi_core (
    input  logic         clk,
    input  logic         rst_n,
    input  logic [39:0]  frame_data,
    input  logic         frame_valid_toggle,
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
    output logic         cmd_start,
    output logic         cmd_start_toggle,
    output logic [31:0]  read_data,
    output logic         pll_enable,
    output logic [1:0]   pll_div_sel,
    output logic         mem_sel_aes
);

    // 1. CDC FF sync (inalterado)
    (* async_reg = "true" *) logic ff1, ff2;
    logic ff3;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ff1 <= 1'b0; ff2 <= 1'b0; ff3 <= 1'b0;
        end else begin
            ff1 <= frame_valid_toggle;
            ff2 <= ff1;
            ff3 <= ff2;
        end
    end
    wire frame_pulse = ff2 ^ ff3;

    // 2. Status 2FF sync (inalterado)
    (* async_reg = "true" *) logic       sbusy_s1, sdone_s1, serr_s1;
    (* async_reg = "true" *) logic [8:0] sbd_s1;
    logic        sbusy_s2, sdone_s2, serr_s2;
    logic [8:0]  sbd_s2;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sbusy_s1 <= 1'b0; sbusy_s2 <= 1'b0;
            sdone_s1 <= 1'b0; sdone_s2 <= 1'b0;
            serr_s1  <= 1'b0; serr_s2  <= 1'b0;
            sbd_s1   <= 9'd0; sbd_s2   <= 9'd0;
        end else begin
            sbusy_s1 <= status_busy;         sbusy_s2 <= sbusy_s1;
            sdone_s1 <= status_done;         sdone_s2 <= sdone_s1;
            serr_s1  <= status_error;        serr_s2  <= serr_s1;
            sbd_s1   <= status_blocks_done;  sbd_s2   <= sbd_s1;
        end
    end

    // 3. NOVO: estágio de pipeline — registra os campos do frame
    logic        pipe_valid_q;
    logic        pipe_rwb_q;
    logic [5:0]  pipe_addr_q;
    logic [31:0] pipe_wdata_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pipe_valid_q <= 1'b0;
            pipe_rwb_q   <= 1'b0;
            pipe_addr_q  <= 6'd0;
            pipe_wdata_q <= 32'd0;
        end else begin
            pipe_valid_q <= frame_pulse;
            if (frame_pulse) begin
                pipe_rwb_q   <= frame_data[39];
                pipe_addr_q  <= frame_data[38:33];
                pipe_wdata_q <= frame_data[31:0];
            end
        end
    end

    // 4. Register bank (usa pipe_*)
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
        end else if (pipe_valid_q && !pipe_rwb_q) begin
            case (pipe_addr_q)
                ADDR_KEY0:       key_q[127:96]    <= pipe_wdata_q;
                ADDR_KEY1:       key_q[95:64]     <= pipe_wdata_q;
                ADDR_KEY2:       key_q[63:32]     <= pipe_wdata_q;
                ADDR_KEY3:       key_q[31:0]      <= pipe_wdata_q;
                ADDR_IV0:        iv_q[127:96]     <= pipe_wdata_q;
                ADDR_IV1:        iv_q[95:64]      <= pipe_wdata_q;
                ADDR_IV2:        iv_q[63:32]      <= pipe_wdata_q;
                ADDR_IV3:        iv_q[31:0]       <= pipe_wdata_q;
                ADDR_CTR_HI:     counter_q[63:32] <= pipe_wdata_q;
                ADDR_CTR_LO:     counter_q[31:0]  <= pipe_wdata_q;
                ADDR_NUM_BLOCKS: num_blocks_q     <= pipe_wdata_q[8:0];
                ADDR_AES_CTRL: begin
                    decrypt_q <= pipe_wdata_q[1];
                    mode_q    <= pipe_wdata_q[4:2];
                end
                ADDR_SYS_CTRL: begin
                    mem_sel_aes_q <= pipe_wdata_q[0];
                    pll_enable_q  <= pipe_wdata_q[1];
                    pll_div_sel_q <= pipe_wdata_q[3:2];
                end
                default: ;
            endcase
        end
    end

    // 5. cmd_start (usa pipe_*)
    logic cmd_start_q;
    logic cmd_start_toggle_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_start_q        <= 1'b0;
            cmd_start_toggle_q <= 1'b0;
        end else begin
            cmd_start_q <= 1'b0;
            if (pipe_valid_q && !pipe_rwb_q && (pipe_addr_q == ADDR_AES_CTRL) && pipe_wdata_q[0]) begin
                cmd_start_q        <= 1'b1;
                cmd_start_toggle_q <= ~cmd_start_toggle_q;
            end
        end
    end

    assign cmd_start        = cmd_start_q;
    assign cmd_start_toggle = cmd_start_toggle_q;

    // 6. Read data (usa pipe_*)
    logic [31:0] read_data_q;

    wire [31:0] aes_status_word = {
        20'd0,
        sbd_s2,
        serr_s2,
        sdone_s2,
        sbusy_s2
    };

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            read_data_q <= 32'd0;
        end else if (pipe_valid_q && pipe_rwb_q) begin
            case (pipe_addr_q)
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

    // 7. Outputs
    assign cfg_key        = key_q;
    assign cfg_iv         = iv_q;
    assign cfg_counter    = counter_q;
    assign cfg_num_blocks = num_blocks_q;
    assign cfg_mode       = mode_q;
    assign cfg_decrypt    = decrypt_q;
    assign pll_enable     = pll_enable_q;
    assign pll_div_sel    = pll_div_sel_q;
    assign mem_sel_aes    = mem_sel_aes_q;

    // 8. SVA
    // synthesis translate_off
    property p_sel_change_aes_idle;
        @(posedge clk) $changed(mem_sel_aes_q) |-> !sbusy_s2;
    endproperty
    ap_sel_change_aes_idle: assert property (p_sel_change_aes_idle)
        else $error("[CDC-SVA] mem_sel_aes changed while AES busy");
    // synthesis translate_on

endmodule