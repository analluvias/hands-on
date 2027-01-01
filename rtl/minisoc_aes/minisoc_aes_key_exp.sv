// =============================================================================
// minisoc_aes_key_exp.sv — W10-03 (FSM one-hot + per-bit next-state + unique case)
//
// Mudanças vs. W10-02c:
//   // >>> W10-03: state (3 bits, 8 estados) → state_oh[7:0] (one-hot).
//   // >>> W10-03: next-state por bit (AND-OR, sem priority encoder).
//   // >>> W10-03: unique case (1'b1) no always_ff de ações.
//   // >>> W10-03: aliases st_key_* (1 fio por estado) para leitura.
//   // >>> W10-03: reset state_oh <= 8'b1 (ST_KEY_IDLE = bit 0).
//
// Efeito: data_arrival do FSM cai ~0.97 → ~0.3–0.4 ns; MCP 2 (honesto)
// passa a ser suficiente; MCP 3 (otimista) removido.
// =============================================================================

module minisoc_aes_key_exp (
    input  logic          clk,
    input  logic          rst_n,
    input  logic          start,
    input  logic [127:0]  key_in,
    input  logic [3:0]    round_idx,
    output logic [127:0]  round_key,
    output logic          ready
);

    // =========================================================================
    // // >>> W10-03: FSM one-hot (8 bits). Cada estado é 1 fio → state_oh[ST_X].
    // =========================================================================
    localparam int N_KEY_STATES = 8;

    localparam int ST_KEY_IDLE  = 0;
    localparam int ST_KEY_WAIT1 = 1;
    localparam int ST_KEY_WAIT2 = 2;
    localparam int ST_KEY_SBOX  = 3;
    localparam int ST_KEY_WAIT3 = 4;
    localparam int ST_KEY_WAIT4 = 5;
    localparam int ST_KEY_XOR   = 6;
    localparam int ST_KEY_DONE  = 7;

    logic [N_KEY_STATES-1:0] state_oh;

    // // >>> W10-03: aliases de leitura (1 fio cada; sem decode)
    wire st_key_idle  = state_oh[ST_KEY_IDLE];
    wire st_key_wait1 = state_oh[ST_KEY_WAIT1];
    wire st_key_wait2 = state_oh[ST_KEY_WAIT2];
    wire st_key_sbox  = state_oh[ST_KEY_SBOX];
    wire st_key_wait3 = state_oh[ST_KEY_WAIT3];
    wire st_key_wait4 = state_oh[ST_KEY_WAIT4];
    wire st_key_xor   = state_oh[ST_KEY_XOR];
    wire st_key_done  = state_oh[ST_KEY_DONE];

    logic [127:0] rk_bank [0:10];
    logic [127:0] w_prev;
    logic [31:0]  sub_word_q;
    logic [7:0]   rcon;
    logic [3:0]   cnt;

    function automatic logic [7:0] xtime(input logic [7:0] b);
        return b[7] ? ((b << 1) ^ 8'h1B) : (b << 1);
    endfunction

    // S-box comb (lê w_prev)
    wire [31:0] w_cw3   = w_prev[31:0];
    wire [31:0] rot_cw3 = {w_cw3[23:0], w_cw3[31:24]};
    wire [7:0]  sb0, sb1, sb2, sb3;
    minisoc_aes_sbox u_sb0 (.in(rot_cw3[31:24]), .out(sb0));
    minisoc_aes_sbox u_sb1 (.in(rot_cw3[23:16]), .out(sb1));
    minisoc_aes_sbox u_sb2 (.in(rot_cw3[15: 8]), .out(sb2));
    minisoc_aes_sbox u_sb3 (.in(rot_cw3[ 7: 0]), .out(sb3));
    wire [31:0] sub_word_comb = {sb0, sb1, sb2, sb3};

    // XOR tree (lê sub_word_q)
    wire [31:0] w_cw0 = w_prev[127:96];
    wire [31:0] w_cw1 = w_prev[95:64];
    wire [31:0] w_cw2 = w_prev[63:32];
    wire [31:0] rcon_word = {rcon, 24'h0};
    wire [31:0] nw0 = w_cw0 ^ sub_word_q ^ rcon_word;
    wire [31:0] nw1 = w_cw1 ^ nw0;
    wire [31:0] nw2 = w_cw2 ^ nw1;
    wire [31:0] nw3 = w_cw3 ^ nw2;
    wire [127:0] new_rk = {nw0, nw1, nw2, nw3};

    // =========================================================================
    // // >>> W10-03: LEAVE conditions (1 wire cada) + next-state POR BIT
    // // >>> W10-03: Elimina o priority encoder do case(state) no state_oh.
    // =========================================================================
    wire leave_idle  = (st_key_idle || st_key_done) && start;
    wire leave_wait1 = st_key_wait1;
    wire leave_wait2 = st_key_wait2;
    wire leave_sbox  = st_key_sbox;
    wire leave_wait3 = st_key_wait3;
    wire leave_wait4 = st_key_wait4;
    wire leave_xor   = st_key_xor;
    wire leave_xor_done   = leave_xor && (cnt == 4'd10);
    wire leave_xor_loop   = leave_xor && (cnt != 4'd10);

    logic [N_KEY_STATES-1:0] state_oh_next;
    always_comb begin
        state_oh_next = '0;
        state_oh_next[ST_KEY_IDLE]  = (st_key_idle || st_key_done) && !start;
        state_oh_next[ST_KEY_WAIT1] = leave_idle || leave_xor_loop || (st_key_wait1 && !leave_wait1);
        state_oh_next[ST_KEY_WAIT2] = leave_wait1 || (st_key_wait2 && !leave_wait2);
        state_oh_next[ST_KEY_SBOX]  = leave_wait2 || (st_key_sbox  && !leave_sbox);
        state_oh_next[ST_KEY_WAIT3] = leave_sbox  || (st_key_wait3 && !leave_wait3);
        state_oh_next[ST_KEY_WAIT4] = leave_wait3 || (st_key_wait4 && !leave_wait4);
        state_oh_next[ST_KEY_XOR]   = leave_wait4 || (st_key_xor   && !leave_xor);
        state_oh_next[ST_KEY_DONE]  = leave_xor_done || (st_key_done && !leave_idle);
    end

    // =========================================================================
    // // >>> W10-03: state_oh registrado separado (só captura next)
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) state_oh <= 8'b1 << ST_KEY_IDLE;
        else        state_oh <= state_oh_next;
    end

    // =========================================================================
    // // >>> W10-03: Ação (cnt, rcon, sub_word_q) — unique case (1'b1)
    // // >>> W10-03: NÃO atualiza state_oh (transições vêm do next-state).
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt        <= 4'd0;
            rcon       <= 8'h01;
            sub_word_q <= 32'd0;
        end else begin
            // >>> W10-03: unique case (1'b1) — one-hot → paralelo
            unique case (1'b1)
                st_key_idle, st_key_done: begin
                    if (start) begin
                        rcon <= 8'h01;
                        cnt  <= 4'd1;
                    end
                end

                st_key_sbox: sub_word_q <= sub_word_comb;

                st_key_xor: begin
                    rcon <= xtime(rcon);
                    if (cnt != 4'd10) cnt <= cnt + 4'd1;
                end

                default: ;
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // DATA BANK: rk_bank e w_prev (SEM async reset)
    // // >>> W10-03: state == ST_KEY_IDLE/DONE/XOR → st_key_*
    // -------------------------------------------------------------------------
    always_ff @(posedge clk) begin
        if ((st_key_idle || st_key_done) && start) begin
            rk_bank[0] <= key_in;
            w_prev     <= key_in;
        end else if (st_key_xor) begin
            rk_bank[cnt] <= new_rk;
            w_prev       <= new_rk;
        end
    end

    // Mux 11:1 de round_key
    always_comb begin
        unique case (round_idx)
            4'd0 :   round_key = rk_bank[0];
            4'd1 :   round_key = rk_bank[1];
            4'd2 :   round_key = rk_bank[2];
            4'd3 :   round_key = rk_bank[3];
            4'd4 :   round_key = rk_bank[4];
            4'd5 :   round_key = rk_bank[5];
            4'd6 :   round_key = rk_bank[6];
            4'd7 :   round_key = rk_bank[7];
            4'd8 :   round_key = rk_bank[8];
            4'd9 :   round_key = rk_bank[9];
            4'd10:   round_key = rk_bank[10];
            default: round_key = rk_bank[0];
        endcase
    end

    // // >>> W10-03: ready = st_key_done (1 fio)
    assign ready = st_key_done;

endmodule