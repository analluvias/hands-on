// =============================================================================
// minisoc_aes_key_exp.sv — versão com S-box pipeline (S8-9, dívida técnica)
//
// Mudança vs. S8-8:
//   - S-box (combinacional 256:1, ~1.4 ns) agora é registrado em sub_word_q.
//   - 5 sub-estados por round: WAIT1, WAIT2, SBOX, WAIT3, XOR.
//   - MCP 6 (dishonest) → MCP 3 (S-box) + MCP 2 (XOR) — ambos honestos.
//   - Latência: 50 ciclos (era 10). BlockGuide não especifica latência.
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

    typedef enum logic [2:0] {
        ST_KEY_IDLE  = 3'd0,
        ST_KEY_WAIT1 = 3'd1,   // espera w_prev estabilizar (round N)
        ST_KEY_WAIT2 = 3'd2,
        ST_KEY_SBOX  = 3'd3,   // sub_word_q <= S-box(rot(w_prev.cw3))
        ST_KEY_WAIT3 = 3'd4,   // espera sub_word_q estabilizar
        ST_KEY_XOR   = 3'd5,   // new_rk = f(w_prev, sub_word_q, rcon) → rk_bank, w_prev
        ST_KEY_DONE  = 3'd6
    } key_exp_state_t;

    key_exp_state_t state;

    logic [127:0] rk_bank [0:10];
    logic [127:0] w_prev;
    logic [31:0]  sub_word_q;    // NOVO: S-box output registrado
    logic [7:0]   rcon;
    logic [3:0]   cnt;

    function automatic logic [7:0] xtime(input logic [7:0] b);
        return b[7] ? ((b << 1) ^ 8'h1B) : (b << 1);
    endfunction

    // S-box comb (lê w_prev, capturado no ST_KEY_SBOX)
    wire [31:0] w_cw3   = w_prev[31:0];
    wire [31:0] rot_cw3 = {w_cw3[23:0], w_cw3[31:24]};
    wire [7:0]  sb0, sb1, sb2, sb3;
    minisoc_aes_sbox u_sb0 (.in(rot_cw3[31:24]), .out(sb0));
    minisoc_aes_sbox u_sb1 (.in(rot_cw3[23:16]), .out(sb1));
    minisoc_aes_sbox u_sb2 (.in(rot_cw3[15: 8]), .out(sb2));
    minisoc_aes_sbox u_sb3 (.in(rot_cw3[ 7: 0]), .out(sb3));
    wire [31:0] sub_word_comb = {sb0, sb1, sb2, sb3};

    // XOR tree (lê sub_word_q, capturado no ST_KEY_XOR)
    wire [31:0] w_cw0 = w_prev[127:96];
    wire [31:0] w_cw1 = w_prev[95:64];
    wire [31:0] w_cw2 = w_prev[63:32];
    wire [31:0] rcon_word = {rcon, 24'h0};
    wire [31:0] nw0 = w_cw0 ^ sub_word_q ^ rcon_word;
    wire [31:0] nw1 = w_cw1 ^ nw0;
    wire [31:0] nw2 = w_cw2 ^ nw1;
    wire [31:0] nw3 = w_cw3 ^ nw2;
    wire [127:0] new_rk = {nw0, nw1, nw2, nw3};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= ST_KEY_IDLE;
            cnt        <= 4'd0;
            rcon       <= 8'h01;
            sub_word_q <= 32'd0;
        end else begin
            case (state)
                ST_KEY_IDLE, ST_KEY_DONE: begin
                    if (start) begin
                        rk_bank[0] <= key_in;
                        w_prev     <= key_in;
                        rcon       <= 8'h01;
                        cnt        <= 4'd1;
                        state      <= ST_KEY_WAIT1;
                    end
                end

                ST_KEY_WAIT1: state <= ST_KEY_WAIT2;
                ST_KEY_WAIT2: state <= ST_KEY_SBOX;

                ST_KEY_SBOX: begin
                    sub_word_q <= sub_word_comb;
                    state      <= ST_KEY_WAIT3;
                end

                ST_KEY_WAIT3: state <= ST_KEY_XOR;

                ST_KEY_XOR: begin
                    rk_bank[cnt] <= new_rk;
                    w_prev       <= new_rk;
                    rcon         <= xtime(rcon);
                    if (cnt == 4'd10) begin
                        state <= ST_KEY_DONE;
                    end else begin
                        cnt   <= cnt + 4'd1;
                        state <= ST_KEY_WAIT1;
                    end
                end

                default: state <= ST_KEY_IDLE;
            endcase
        end
    end

    // Mux 11:1 de round_key (inalterado)
    always_comb begin
        case (round_idx)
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

    assign ready = (state == ST_KEY_DONE);

endmodule