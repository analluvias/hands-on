// =============================================================================
// minisoc_aes_top.sv — versão Issue 6 (Semana 7)
//
// Mudanças vs. versão anterior:
//   V-1: input cmd_start_toggle (toggle de clk). Internamente, 2FF + edge
//        detect em sys_clk geram o pulse local cmd_start_sync consumido pela
//        FSM. O input cmd_start (pulse) foi removido — o TB do módulo
//        atualiza para o novo nome.
//   V-3: 2FF em cfg_* (V-3) no lado sys_clk. FSM captura cfg_*_sync.
//
// Todo o resto do FSM e do datapath permanece idêntico.
// =============================================================================

`default_nettype none

module minisoc_aes_top (
    input  logic         clk,            // sys_clk
    input  logic         rst_n,          // sys_rst_n

    // Config (clk domain; 2FF interno → cfg_*_sync)
    input  logic [127:0] cfg_key,
    input  logic [127:0] cfg_iv,
    input  logic [63:0]  cfg_counter,
    input  logic [8:0]   cfg_num_blocks,
    input  logic [2:0]   cfg_mode,
    input  logic         cfg_decrypt,

    // START: toggle vindo de clk; sincronizado internamente
    input  logic         cmd_start_toggle,

    // Status (raw, sys_clk domain — serão sincronizados em spi_core)
    output logic         status_busy,
    output logic         status_done,
    output logic         status_error,
    output logic [8:0]   status_blocks_done,

    // Interface de memória
    output logic [9:0]   mem_addr,
    output logic [31:0]  mem_wdata,
    output logic         mem_wr_en,
    input  logic [31:0]  mem_rdata
);

    // =========================================================================
    // V-1: 2FF + edge detect no cmd_start_toggle (clk → sys_clk)
    // =========================================================================
    (* async_reg = "true" *) logic cs_ff1, cs_ff2;
    logic cs_ff3;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cs_ff1 <= 1'b0;
            cs_ff2 <= 1'b0;
            cs_ff3 <= 1'b0;
        end else begin
            cs_ff1 <= cmd_start_toggle;
            cs_ff2 <= cs_ff1;
            cs_ff3 <= cs_ff2;
        end
    end

    wire cmd_start_sync = cs_ff2 ^ cs_ff3;

    // =========================================================================
    // V-3: 2FF em cfg_* (clk → sys_clk)
    // =========================================================================
    (* async_reg = "true" *) logic [127:0] key_s1,  key_s2;
    (* async_reg = "true" *) logic [127:0] iv_s1,   iv_s2;
    (* async_reg = "true" *) logic [63:0]  ctr_s1,  ctr_s2;
    (* async_reg = "true" *) logic [8:0]   nb_s1,   nb_s2;
    (* async_reg = "true" *) logic [2:0]   mode_s1, mode_s2;
    (* async_reg = "true" *) logic         dec_s1,  dec_s2;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            key_s1 <= '0; key_s2 <= '0;
            iv_s1  <= '0; iv_s2  <= '0;
            ctr_s1 <= '0; ctr_s2 <= '0;
            nb_s1  <= '0; nb_s2  <= '0;
            mode_s1 <= '0; mode_s2 <= '0;
            dec_s1  <= '0; dec_s2  <= '0;
        end else begin
            key_s1  <= cfg_key;         key_s2  <= key_s1;
            iv_s1   <= cfg_iv;          iv_s2   <= iv_s1;
            ctr_s1  <= cfg_counter;     ctr_s2  <= ctr_s1;
            nb_s1   <= cfg_num_blocks;  nb_s2   <= nb_s1;
            mode_s1 <= cfg_mode;        mode_s2 <= mode_s1;
            dec_s1  <= cfg_decrypt;     dec_s2  <= dec_s1;
        end
    end

    // =========================================================================
    // Captura de config (no START) — usa versões sincronizadas
    // =========================================================================
    logic [127:0] c_key;
    logic [127:0] c_iv;
    logic [63:0]  c_counter;
    logic [8:0]   c_num_blocks;
    logic [2:0]   c_mode;
    logic         c_decrypt;

    logic [127:0] chain_reg;
    logic [63:0]  ctr_reg;

    logic [8:0]   block_idx;
    logic [8:0]   blocks_done_q;

    logic [31:0]  q0, q1, q2, q3;
    wire  [127:0] fetched_data      = {q0, q1, q2, q3};
    wire  [127:0] fetched_data_next = {q0, q1, q2, mem_rdata};

    logic [127:0] state_reg;
    logic [3:0]   round_cnt;
    logic [3:0]   dp_round_idx;
    wire  [127:0] dp_round_key;
    wire  [127:0] dp_out;

    logic         key_start;
    logic         key_ready;

    logic [2:0]   fetch_cnt;
    logic [1:0]   write_cnt;

    typedef enum logic [2:0] {
        ST_IDLE,
        ST_VALIDATE,
        ST_KEY_START,
        ST_KEY_WAIT,
        ST_FETCH,
        ST_ROUNDS,
        ST_WRITE
    } state_t;

    state_t state;

    logic done_q, error_q;

    // =========================================================================
    // Derivados
    // =========================================================================
    wire use_inv = c_decrypt && (c_mode != 3'b101);

    wire cfg_valid = (c_num_blocks != 9'd0)
                  && (c_num_blocks <= 9'd256)
                  && ((c_mode == 3'b000) || (c_mode == 3'b001) || (c_mode == 3'b101));

    wire [127:0] ctr_iv_xor = c_iv ^ {64'h0, ctr_reg};

    wire [127:0] aes_input_pre_rk;
    assign aes_input_pre_rk = (c_mode == 3'b101)                    ? ctr_iv_xor
                            : (c_mode == 3'b001 && !use_inv)        ? (fetched_data_next ^ chain_reg)
                            :                                          fetched_data_next;

    wire [127:0] state_in_initial = aes_input_pre_rk ^ dp_round_key;

    wire [127:0] final_data = (c_mode == 3'b101)                    ? (fetched_data ^ state_reg)
                            : (c_mode == 3'b001 && use_inv)         ? (state_reg ^ chain_reg)
                            :                                          state_reg;

    wire [9:0] block_base = {block_idx[7:0], 2'b00};

    // =========================================================================
    // Sub-módulos
    // =========================================================================
    minisoc_aes_key_exp u_key_exp (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (key_start),
        .key_in    (c_key),
        .round_idx (dp_round_idx),
        .round_key (dp_round_key),
        .ready     (key_ready)
    );

    minisoc_aes_dp u_dp (
        .state_in  (state_reg),
        .round_cnt (round_cnt),
        .round_key (dp_round_key),
        .mode      (c_mode),
        .decrypt   (c_decrypt),
        .state_out (dp_out)
    );

    // =========================================================================
    // round_idx
    // =========================================================================
    always_comb begin
        if (state == ST_FETCH && fetch_cnt == 3'd4)
            dp_round_idx = use_inv ? 4'd10 : 4'd0;
        else if (state == ST_ROUNDS)
            dp_round_idx = use_inv ? (4'd9 - round_cnt) : (round_cnt + 4'd1);
        else
            dp_round_idx = 4'd0;
    end

    // =========================================================================
    // Interface de memória
    // =========================================================================
    always_comb begin
        mem_addr  = 10'd0;
        mem_wdata = 32'd0;
        mem_wr_en = 1'b0;

        case (state)
            ST_FETCH: begin
                mem_addr  = block_base + {7'd0, fetch_cnt};
                mem_wr_en = 1'b0;
            end
            ST_WRITE: begin
                mem_addr  = block_base + {8'd0, write_cnt};
                mem_wr_en = 1'b1;
                case (write_cnt)
                    2'd0: mem_wdata = final_data[127:96];
                    2'd1: mem_wdata = final_data[95:64];
                    2'd2: mem_wdata = final_data[63:32];
                    2'd3: mem_wdata = final_data[31:0];
                endcase
            end
            default: ;
        endcase
    end

    // =========================================================================
    // FSM — usa cmd_start_sync e cfg_*_sync
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= ST_IDLE;
            c_key         <= 128'd0;
            c_iv          <= 128'd0;
            c_counter     <= 64'd0;
            c_num_blocks  <= 9'd0;
            c_mode        <= 3'd0;
            c_decrypt     <= 1'b0;
            chain_reg     <= 128'd0;
            ctr_reg       <= 64'd0;
            block_idx     <= 9'd0;
            blocks_done_q <= 9'd0;
            q0            <= 32'd0;
            q1            <= 32'd0;
            q2            <= 32'd0;
            q3            <= 32'd0;
            state_reg     <= 128'd0;
            round_cnt     <= 4'd0;
            fetch_cnt     <= 3'd0;
            write_cnt     <= 2'd0;
            key_start     <= 1'b0;
            done_q        <= 1'b0;
            error_q       <= 1'b0;
        end else begin
            key_start <= 1'b0;

            case (state)
                ST_IDLE: begin
                    if (cmd_start_sync) begin
                        // Usa cfg_* SINCRONIZADOS (V-3)
                        c_key         <= key_s2;
                        c_iv          <= iv_s2;
                        c_counter     <= ctr_s2;
                        c_num_blocks  <= nb_s2;
                        c_mode        <= mode_s2;
                        c_decrypt     <= dec_s2;
                        done_q        <= 1'b0;
                        error_q       <= 1'b0;
                        state         <= ST_VALIDATE;
                    end
                end

                ST_VALIDATE: begin
                    blocks_done_q <= 9'd0;
                    if (cfg_valid) begin
                        chain_reg <= c_iv;
                        ctr_reg   <= c_counter;
                        block_idx <= 9'd0;
                        key_start <= 1'b1;
                        state     <= ST_KEY_START;
                    end else begin
                        error_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end
                end

                ST_KEY_START: begin
                    state <= ST_KEY_WAIT;
                end

                ST_KEY_WAIT: begin
                    if (key_ready) begin
                        fetch_cnt <= 3'd0;
                        state     <= ST_FETCH;
                    end
                end

                ST_FETCH: begin
                    case (fetch_cnt)
                        3'd0: fetch_cnt <= 3'd1;
                        3'd1: begin q0 <= mem_rdata; fetch_cnt <= 3'd2; end
                        3'd2: begin q1 <= mem_rdata; fetch_cnt <= 3'd3; end
                        3'd3: begin q2 <= mem_rdata; fetch_cnt <= 3'd4; end
                        3'd4: begin
                            q3        <= mem_rdata;
                            state_reg <= state_in_initial;
                            round_cnt <= 4'd0;
                            state     <= ST_ROUNDS;
                        end
                        default: fetch_cnt <= 3'd0;
                    endcase
                end

                ST_ROUNDS: begin
                    state_reg <= dp_out;
                    if (round_cnt == 4'd9) begin
                        write_cnt <= 2'd0;
                        state     <= ST_WRITE;
                    end else begin
                        round_cnt <= round_cnt + 4'd1;
                    end
                end

                ST_WRITE: begin
                    if (write_cnt == 2'd3) begin
                        if (c_mode == 3'b001) begin
                            chain_reg <= use_inv ? fetched_data : state_reg;
                        end else if (c_mode == 3'b101) begin
                            ctr_reg <= ctr_reg + 64'd1;
                        end

                        blocks_done_q <= block_idx + 9'd1;

                        if ((block_idx + 9'd1) == c_num_blocks) begin
                            done_q <= 1'b1;
                            state  <= ST_IDLE;
                        end else begin
                            block_idx <= block_idx + 9'd1;
                            fetch_cnt <= 3'd0;
                            state     <= ST_FETCH;
                        end
                    end else begin
                        write_cnt <= write_cnt + 2'd1;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

    assign status_busy        = (state != ST_IDLE);
    assign status_done        = done_q;
    assign status_error       = error_q;
    assign status_blocks_done = blocks_done_q;

endmodule

`default_nettype wire