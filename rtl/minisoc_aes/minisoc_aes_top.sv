// =============================================================================
// minisoc_aes_top.sv — W11-01 (cmd_start_sync_q + ST_IDLE estendido)
//
// Mudanças vs. W10-02c:
//   // >>> W11-01: cmd_start_sync_q (1 FF) registra o XOR do CDC.
//   // >>> W11-01: path cs_ff3 → cmd_start_sync_q é 1 ciclo (MCP 1 honesto).
//   // >>> W11-01: idle_cnt (2 bits) — ST_IDLE ≥ 4 ciclos com cmd_start_sync_q=1.
//   // >>> W11-01: leave_idle = st_idle && cmd_start_sync_q && idle_cnt==3.
//   // >>> W11-01: blocks_remaining MCP 4 HONESTO (dwell real ≥ 4 ciclos).
//   // >>> W11-01: +1 FF (cmd_start_sync_q) + 2 FFs (idle_cnt) = +3 FFs.
//   // >>> W11-01: +3 ciclos de latência no ST_IDLE → ST_VALIDATE_1.
// =============================================================================

`default_nettype none

module minisoc_aes_top (
    input  logic         clk,
    input  logic         rst_n,

    input  logic [127:0] cfg_key,
    input  logic [127:0] cfg_iv,
    input  logic [63:0]  cfg_counter,
    input  logic [8:0]   cfg_num_blocks,
    input  logic [2:0]   cfg_mode,
    input  logic         cfg_decrypt,

    input  logic         cmd_start_toggle,

    output logic         status_busy,
    output logic         status_done,
    output logic         status_error,
    output logic [8:0]   status_blocks_done,

    output logic [9:0]   mem_addr,
    output logic [31:0]  mem_wdata,
    output logic         mem_wr_en,
    input  logic [31:0]  mem_rdata
);

    // =========================================================================
    // 2FF CDC em cmd_start_toggle (clk → sys_clk)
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
    // // >>> W11-01: cmd_start_sync_q (1 FF) — tira o XOR do CDC do path crítico.
    // // >>> W11-01: path cs_ff3 → cmd_start_sync_q é 1 ciclo (MCP 1 honesto).
    // =========================================================================
    logic cmd_start_sync_q;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) cmd_start_sync_q <= 1'b0;
        else        cmd_start_sync_q <= cmd_start_sync;
    end

    // =========================================================================
    // 2FF CDC em cfg_* (clk → sys_clk)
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
    // Registradores de configuração
    // =========================================================================
    logic [127:0] c_key;
    logic [127:0] c_iv;
    logic [63:0]  c_counter;
    logic [8:0]   c_num_blocks;
    logic [2:0]   c_mode;
    logic         c_decrypt;
    logic         c_use_inv;

    logic [127:0] chain_reg;
    logic [63:0]  ctr_reg;
    logic [8:0]   block_idx;
    logic [8:0]   blocks_done_q;

    logic [31:0]  q0, q1, q2, q3;
    wire  [127:0] fetched_data = {q0, q1, q2, q3};

    logic [127:0] state_reg;
    logic [3:0]   round_cnt;
    logic [3:0]   dp_round_idx;
    logic [3:0]   round_idx_q;
    logic [127:0] round_key_q;
    wire  [127:0] dp_round_key;
    wire  [127:0] dp_out;

    logic         key_start;
    logic         key_ready;

    logic [2:0]   fetch_cnt;
    logic [1:0]   write_cnt;
    logic [2:0]   sub_cnt;

    logic        cfg_valid_q;
    logic [8:0]  blocks_remaining;

    logic [1:0]  sub_phase_q;
    logic [1:0]  sub_action_q;
    logic [3:0]  drain_cnt;

    // =========================================================================
    // // >>> W11-01: idle_cnt (2 bits) — estende ST_IDLE para ≥ 4 ciclos
    // // >>> W11-01: com cmd_start_sync_q=1, para tornar blocks_remaining
    // //             MCP 4 HONESTO (dwell real ≥ 4 ciclos).
    // =========================================================================
    logic [1:0] idle_cnt;

    localparam int N_STATES = 12;

    localparam int ST_IDLE        = 0;
    localparam int ST_VALIDATE_1  = 1;
    localparam int ST_VALIDATE_2  = 2;
    localparam int ST_VALIDATE_3  = 3;
    localparam int ST_VALIDATE_4  = 4;
    localparam int ST_KEY_START   = 5;
    localparam int ST_KEY_WAIT    = 6;
    localparam int ST_FETCH       = 7;
    localparam int ST_FETCH_PREP  = 8;
    localparam int ST_ROUNDS      = 9;
    localparam int ST_WRITE       = 10;
    localparam int ST_WRITE_DRAIN = 11;

    logic [N_STATES-1:0] state_oh;

    wire st_idle        = state_oh[ST_IDLE];
    wire st_validate_1  = state_oh[ST_VALIDATE_1];
    wire st_validate_2  = state_oh[ST_VALIDATE_2];
    wire st_validate_3  = state_oh[ST_VALIDATE_3];
    wire st_validate_4  = state_oh[ST_VALIDATE_4];
    wire st_key_start   = state_oh[ST_KEY_START];
    wire st_key_wait    = state_oh[ST_KEY_WAIT];
    wire st_fetch       = state_oh[ST_FETCH];
    wire st_fetch_prep  = state_oh[ST_FETCH_PREP];
    wire st_rounds      = state_oh[ST_ROUNDS];
    wire st_write       = state_oh[ST_WRITE];
    wire st_write_drain = state_oh[ST_WRITE_DRAIN];

    logic done_q, error_q;
    logic is_last_q;
    logic en_q0, en_q1, en_q2, en_q3;

    // =========================================================================
    // Derivados
    // =========================================================================
    wire cfg_valid = (c_num_blocks != 9'd0)
                  && (c_num_blocks <= 9'd256)
                  && ((c_mode == 3'b000) || (c_mode == 3'b001) || (c_mode == 3'b101));

    wire [127:0] ctr_iv_xor = c_iv ^ {64'h0, ctr_reg};

    wire [127:0] aes_input_pre_rk;
    assign aes_input_pre_rk = (c_mode == 3'b101)               ? ctr_iv_xor
                            : (c_mode == 3'b001 && !c_use_inv) ? (fetched_data ^ chain_reg)
                            :                                     fetched_data;

    wire [127:0] state_in_initial = aes_input_pre_rk ^ round_key_q;

    wire [127:0] final_data = (c_mode == 3'b101)               ? (fetched_data ^ state_reg)
                            : (c_mode == 3'b001 && c_use_inv)  ? (state_reg ^ chain_reg)
                            :                                     state_reg;

    wire [9:0] block_base = {block_idx[7:0], 2'b00};

    wire sub_tick = (sub_phase_q == 2'd3);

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

    // round_idx (combinacional)
    always_comb begin
        if (st_fetch && fetch_cnt == 3'd4)
            dp_round_idx = c_use_inv ? 4'd10 : 4'd0;
        else
            dp_round_idx = round_idx_q;
    end

    // =========================================================================
    // Interface de memória
    // =========================================================================
    always_comb begin
        mem_addr  = 10'd0;
        mem_wdata = 32'd0;
        mem_wr_en = 1'b0;

        unique case (1'b1)
            st_fetch: begin
                mem_addr  = block_base + {7'd0, fetch_cnt};
                mem_wr_en = 1'b0;
            end
            st_write: begin
                mem_addr  = block_base + {8'd0, write_cnt};
                mem_wr_en = 1'b1;
                unique case (write_cnt)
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
    // sub_phase_q (contador 0..3) — reset fora de FETCH/FETCH_PREP/ROUNDS
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) sub_phase_q <= 2'd0;
        else if (st_fetch || st_fetch_prep || st_rounds)
            sub_phase_q <= sub_phase_q + 2'd1;
        else
            sub_phase_q <= 2'd0;
    end

    // =========================================================================
    // sub_action_q (pre-decode do state para ação em sub_cnt)
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) sub_action_q <= 2'd0;
        else unique case (1'b1)
            st_fetch:      sub_action_q <= 2'd1;
            st_fetch_prep: sub_action_q <= 2'd2;
            st_rounds:     sub_action_q <= 2'd2;
            default:       sub_action_q <= 2'd0;
        endcase
    end

    // =========================================================================
    // sub_cnt apply block (gated by sub_tick)
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) sub_cnt <= 3'd0;
        else if (sub_tick) begin
            unique case (sub_action_q)
                2'd1: sub_cnt <= sub_cnt ^ 3'd1;
                2'd2: sub_cnt <= (sub_cnt == 3'd7) ? 3'd0 : sub_cnt + 3'd1;
                default: ;
            endcase
        end
    end

    // =========================================================================
    // // >>> W11-01: idle_cnt (2 bits) — conta 0..3 enquanto em ST_IDLE
    // // >>> W11-01: com cmd_start_sync_q=1. Reset ao sair de ST_IDLE.
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) idle_cnt <= 2'd0;
        else if (st_idle && cmd_start_sync_q)
            idle_cnt <= (idle_cnt == 2'd3) ? 2'd3 : idle_cnt + 2'd1;
        else
            idle_cnt <= 2'd0;
    end

    // =========================================================================
    // // >>> W11-01: LEAVE conditions + next-state POR BIT
    // // >>> W11-01: leave_idle usa cmd_start_sync_q && idle_cnt==3 (dwell ≥ 4)
    // =========================================================================
    wire leave_idle          = st_idle        && cmd_start_sync_q && (idle_cnt == 2'd3);
    wire leave_validate_1    = st_validate_1;
    wire leave_validate_2    = st_validate_2;
    wire leave_validate_3    = st_validate_3;
    wire leave_validate_4_ok = st_validate_4  && cfg_valid_q;
    wire leave_validate_4_er = st_validate_4  && !cfg_valid_q;
    wire leave_key_start     = st_key_start;
    wire leave_key_wait      = st_key_wait    && key_ready;
    wire leave_fetch         = st_fetch       && sub_tick && (sub_cnt == 3'd1) && (fetch_cnt == 3'd4);
    wire leave_fetch_prep    = st_fetch_prep  && sub_tick && (sub_cnt == 3'd7);
    wire leave_rounds        = st_rounds      && sub_tick && (sub_cnt == 3'd7) && (round_cnt == 4'd9);
    wire leave_write         = st_write       && (write_cnt == 2'd3);
    wire leave_write_drain   = st_write_drain && (drain_cnt == 4'd9);
    wire drain_to_idle       = leave_write_drain &&  is_last_q;
    wire drain_to_fetch      = leave_write_drain && !is_last_q;

    logic [N_STATES-1:0] state_oh_next;
    always_comb begin
        state_oh_next = '0;
        state_oh_next[ST_IDLE]        = (st_idle && !leave_idle) || leave_validate_4_er || drain_to_idle;
        state_oh_next[ST_VALIDATE_1]  = leave_idle;
        state_oh_next[ST_VALIDATE_2]  = leave_validate_1;
        state_oh_next[ST_VALIDATE_3]  = leave_validate_2;
        state_oh_next[ST_VALIDATE_4]  = leave_validate_3;
        state_oh_next[ST_KEY_START]   = leave_validate_4_ok;
        state_oh_next[ST_KEY_WAIT]    = leave_key_start || (st_key_wait && !key_ready);
        state_oh_next[ST_FETCH]       = leave_key_wait || drain_to_fetch || (st_fetch && !leave_fetch);
        state_oh_next[ST_FETCH_PREP]  = leave_fetch || (st_fetch_prep && !leave_fetch_prep);
        state_oh_next[ST_ROUNDS]      = leave_fetch_prep || (st_rounds && !leave_rounds);
        state_oh_next[ST_WRITE]       = leave_rounds || (st_write && !leave_write);
        state_oh_next[ST_WRITE_DRAIN] = leave_write || (st_write_drain && !leave_write_drain);
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) state_oh <= 12'b1 << ST_IDLE;
        else        state_oh <= state_oh_next;
    end

    // =========================================================================
    // // >>> W11-01: Ação (c_key, chain_reg, etc.) — unique case (1'b1)
    // // >>> W11-01: ST_IDLE usa cmd_start_sync_q (não o XOR combinacional).
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            c_key            <= 128'd0;
            c_iv             <= 128'd0;
            c_counter        <= 64'd0;
            c_num_blocks     <= 9'd0;
            c_mode           <= 3'd0;
            c_decrypt        <= 1'b0;
            c_use_inv        <= 1'b0;
            chain_reg        <= 128'd0;
            ctr_reg          <= 64'd0;
            block_idx        <= 9'd0;
            blocks_done_q    <= 9'd0;
            state_reg        <= 128'd0;
            round_cnt        <= 4'd0;
            round_idx_q      <= 4'd0;
            round_key_q      <= 128'd0;
            fetch_cnt        <= 3'd0;
            write_cnt        <= 2'd0;
            key_start        <= 1'b0;
            done_q           <= 1'b0;
            error_q          <= 1'b0;
            is_last_q        <= 1'b0;
            cfg_valid_q      <= 1'b0;
            blocks_remaining <= 9'd0;
            drain_cnt        <= 4'd0;
        end else begin
            key_start <= 1'b0;

            unique case (1'b1)
                st_idle: begin
                    // // >>> W11-01: usa cmd_start_sync_q (não o XOR combinacional)
                    if (cmd_start_sync_q) begin
                        c_key            <= key_s2;
                        c_iv             <= iv_s2;
                        c_counter        <= ctr_s2;
                        c_num_blocks     <= nb_s2;
                        c_mode           <= mode_s2;
                        c_decrypt        <= dec_s2;
                        c_use_inv        <= dec_s2 && (mode_s2 != 3'b101);
                        done_q           <= 1'b0;
                        error_q          <= 1'b0;
                        blocks_remaining <= nb_s2;
                    end
                end

                st_validate_1: blocks_done_q <= 9'd0;

                st_validate_2: cfg_valid_q <= cfg_valid;

                st_validate_3: ;

                st_validate_4: begin
                    if (cfg_valid_q) begin
                        chain_reg <= c_iv;
                        ctr_reg   <= c_counter;
                        block_idx <= 9'd0;
                        key_start <= 1'b1;
                    end else begin
                        error_q <= 1'b1;
                    end
                end

                st_key_start: ;

                st_key_wait: begin
                    if (key_ready) fetch_cnt <= 3'd0;
                end

                st_fetch: begin
                    if (sub_tick && sub_cnt == 3'd1) begin
                        unique case (fetch_cnt)
                            3'd0: fetch_cnt <= 3'd1;
                            3'd1: fetch_cnt <= 3'd2;
                            3'd2: fetch_cnt <= 3'd3;
                            3'd3: fetch_cnt <= 3'd4;
                            3'd4: round_key_q <= dp_round_key;
                            default: fetch_cnt <= 3'd0;
                        endcase
                    end
                end

                st_fetch_prep: begin
                    if (sub_tick && sub_cnt == 3'd7) begin
                        state_reg   <= state_in_initial;
                        round_cnt   <= 4'd0;
                        round_idx_q <= c_use_inv ? 4'd9 : 4'd1;
                    end
                end

                st_rounds: begin
                    if (sub_tick && sub_cnt == 3'd7) begin
                        state_reg <= dp_out;
                        if (round_cnt == 4'd9) begin
                            write_cnt <= 2'd0;
                            is_last_q <= (blocks_remaining == 9'd1);
                        end else begin
                            round_cnt   <= round_cnt + 4'd1;
                            round_idx_q <= c_use_inv ? (4'd8 - round_cnt)
                                                     : (round_cnt + 4'd2);
                        end
                    end
                end

                st_write: begin
                    if (write_cnt == 2'd3) drain_cnt <= 4'd0;
                    else                   write_cnt <= write_cnt + 2'd1;
                end

                st_write_drain: begin
                    if (drain_cnt == 4'd9) begin
                        drain_cnt <= 4'd0;
                        if (c_mode == 3'b001)
                            chain_reg <= c_use_inv ? fetched_data : state_reg;
                        else if (c_mode == 3'b101)
                            ctr_reg <= ctr_reg + 64'd1;
                        blocks_done_q <= block_idx + 9'd1;
                        if (is_last_q) begin
                            done_q <= 1'b1;
                        end else begin
                            block_idx        <= block_idx + 9'd1;
                            blocks_remaining <= blocks_remaining - 9'd1;
                            fetch_cnt        <= 3'd0;
                        end
                    end else begin
                        drain_cnt <= drain_cnt + 4'd1;
                    end
                end

                default: ;
            endcase
        end
    end

    // =========================================================================
    // Enables de captura dos q*
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            en_q0 <= 1'b0;
            en_q1 <= 1'b0;
            en_q2 <= 1'b0;
            en_q3 <= 1'b0;
        end else begin
            en_q0 <= st_fetch && (sub_cnt == 3'd0) && (fetch_cnt == 3'd0);
            en_q1 <= st_fetch && (sub_cnt == 3'd0) && (fetch_cnt == 3'd1);
            en_q2 <= st_fetch && (sub_cnt == 3'd0) && (fetch_cnt == 3'd2);
            en_q3 <= st_fetch && (sub_cnt == 3'd0) && (fetch_cnt == 3'd3);
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            q0 <= 32'd0;
            q1 <= 32'd0;
            q2 <= 32'd0;
            q3 <= 32'd0;
        end else begin
            if (en_q0) q0 <= mem_rdata;
            if (en_q1) q1 <= mem_rdata;
            if (en_q2) q2 <= mem_rdata;
            if (en_q3) q3 <= mem_rdata;
        end
    end

    assign status_busy        = ~st_idle;
    assign status_done        = done_q;
    assign status_error       = error_q;
    assign status_blocks_done = blocks_done_q;

endmodule

`default_nettype wire