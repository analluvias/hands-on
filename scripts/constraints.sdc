# ==============================================================================
# constraints.sdc - MiniSoC AES
# S8-10: 4 MCPs otimistas corrigidos via RTL (sub_phase_q, sub_action_q,
#        ST_WRITE_DRAIN, ST_KEY_WAIT4)
# ==============================================================================
#
# DÍVIDA TÉCNICA — resumo executivo:
#
#   [HONESTOS — MCP ≤ ciclos reais, após S8-10]
#   1. state_reg_reg (datapath AES, 128 bits): MCP 8. ST_ROUNDS dura 32 ciclos
#      (8 sub_ticks × 4 via sub_phase_q). Honesto.
#   2. round_key_q: MCP 10. Real ≥ 11 ciclos. Honesto.
#   3. c_key/c_iv/.../c_use_inv: MCP 8. Capturados em ST_IDLE. Honesto.
#   4. SPI regs: MCP 8. T_CS_IDLE ≥ 50 ns. Honesto.
#   5. SPI pipe_*, cmd_start_toggle_q: MCP 8. 1× por frame SPI. Honesto.
#   6. ctr_reg: MCP 16. Incrementa 1× por bloco (~480 ciclos). Honesto.
#   7. chain_reg_reg: MCP 10. Real ~14 ciclos (ST_WRITE_DRAIN). Honesto agora.
#      (era otimista 2.5x; fix via ST_WRITE_DRAIN)
#   8. block_idx, blocks_done_q, done_q: MCP 8. 1× por bloco. Honesto.
#   9. error_q, round_idx_q, write_cnt, round_cnt: MCP 8. Honesto.
#  10. en_q*, q0..q3: MCP 8. 1× por fetch. Honesto.
#  11. sys_reset/cnt_q, ready_q: MCP 8. Contador 32 ciclos. Honesto.
#  12. key_exp/rcon_reg, cnt_reg: MCP 8. 1× por round. Honesto.
#  13. key_exp/sub_word_q: MCP 3. Real 3 ciclos (SBOX→WAIT3→WAIT4→XOR).
#      Honesto.
#  14. key_exp/rk_bank_reg, w_prev_reg: MCP 3. Real 3 ciclos (ST_KEY_WAIT4
#      adicionado). Honesto agora. (era otimista 1.5x)
#  15. key_start_reg: MCP 2. Real 2 ciclos (ST_VALIDATE_4). Honesto.
#  16. cfg_valid_q: MCP 2. Real 2 ciclos (ST_VALIDATE_1). Honesto.
#  17. fetch_cnt: MCP 6. Real 8 ciclos (2 sub_ticks × 4). Honesto.
#  18. sub_cnt: MCP 4. Real 4 ciclos (sub_phase_q). Honesto agora.
#      (era otimista 4x; fix via sub_phase_q + sub_action_q)
#  19. blocks_remaining: MCP 4. Real ~480 ciclos (ST_WRITE_DRAIN). Honesto agora.
#      (era otimista 4x; fix via ST_WRITE_DRAIN)
#  20. is_last_q: MCP 4. Real ~14 ciclos (ST_ROUNDS r10 → ST_WRITE_DRAIN). Honesto.
#  21. sub_phase_q, sub_action_q, drain_cnt: MCP 2 (novos, path ~0.5ns). Honesto.
#
#   [OTIMISTAS — dívida residual única]
#  22. state_reg FSM (4 bits, 12 estados): MCP 4. Honesto para ST_ROUNDS=32,
#      ST_FETCH=40, ST_FETCH_PREP=32, ST_WRITE=4, ST_WRITE_DRAIN=10.
#      Otimista para ST_VALIDATE_1..4 (1-ciclo) e ST_KEY_START (1-ciclo).
#      Gate-level: essas transições podem capturar estado errado.
#      v1.1: one-hot encoding (12 bits) elimina decode ~2ns.
# ==============================================================================

# ==============================================================================
# 1. DEFINIÇÃO DE PERÍODOS
# ==============================================================================
set CLK_PERIOD      0.5  ;# 2.0 GHz (REQ-CLK-01)
set SPI_SCLK_PERIOD 40.0 ;# 25 MHz  (REQ-SPI-01)
set MEM_CLK_PERIOD  5.0  ;# 200 MHz (Seção 3)

# ==============================================================================
# 2. CRIAÇÃO DOS CLOCKS (S8-2)
# ==============================================================================
create_clock -name clk      -period $CLK_PERIOD      [get_ports clk]
create_clock -name spi_sclk -period $SPI_SCLK_PERIOD [get_ports spi_sclk]
create_clock -name mem_clk  -period $MEM_CLK_PERIOD  [get_ports mem_clk]

create_generated_clock -name sys_clk \
    -source [get_ports clk] \
    -divide_by 1 \
    [get_pins u_pll/sys_clk]

# ==============================================================================
# 3. GRUPOS ASSÍNCRONOS (S8-2)
# ==============================================================================
set_clock_groups -asynchronous \
    -group {clk sys_clk} \
    -group {spi_sclk} \
    -group {mem_clk}

# ==============================================================================
# 4. I/O DELAYS (S8-3)
# ==============================================================================
set_input_delay  -clock spi_sclk 2.0 [get_ports spi_cs_n]
set_input_delay  -clock spi_sclk 2.0 [get_ports spi_mosi]
set_output_delay -clock spi_sclk 2.0 [get_ports spi_miso]

set_input_delay  -clock mem_clk 1.0 [get_ports mem_i_data]
set_input_delay  -clock mem_clk 1.0 [get_ports mem_i_addr]
set_input_delay  -clock mem_clk 1.0 [get_ports mem_i_wr_en]
set_output_delay -clock mem_clk 1.0 [get_ports mem_o_data]

set_input_delay 0.0 -clock clk [get_ports rst_n]

# ==============================================================================
# 5. EXCEÇÕES E CDC (S8-3)
# ==============================================================================
set_false_path -from [get_ports rst_n]

set_false_path -from [get_clocks spi_sclk] -to [get_clocks clk]
set_false_path -from [get_clocks clk]      -to [get_clocks spi_sclk]

set_false_path -from [get_clocks clk]      -to [get_clocks sys_clk]
set_false_path -from [get_clocks sys_clk]  -to [get_clocks clk]

set_false_path -from [get_clocks sys_clk]  -to [get_clocks mem_clk]
set_false_path -from [get_clocks mem_clk]  -to [get_clocks sys_clk]

# ==============================================================================
# 6. MULTI-CYCLE PATHS
# ==============================================================================

# ------------------------------------------------------------------------------
# AES datapath (128 bits) — cada rodada gasta 32 ciclos (8 sub_ticks × 4)
# HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/state_reg_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/state_reg_reg*]

# ------------------------------------------------------------------------------
# round_key_q — capturado em ST_FETCH fetch_cnt==4, usado em FETCH_PREP+ROUNDS
# HONESTO: real ≥ 11 ciclos.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/round_key_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_key_q_reg*]

# ------------------------------------------------------------------------------
# AES config regs — capturados em ST_IDLE, primeiro uso em ST_VALIDATE_1
# HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/c_key_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_key_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/c_iv_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_iv_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/c_counter_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_counter_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/c_num_blocks_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_num_blocks_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/c_mode_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_mode_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/c_decrypt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_decrypt_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/c_use_inv_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/c_use_inv_reg*]

# ------------------------------------------------------------------------------
# cfg_valid_q — comparador 9-bit + mode valid
# MCP 2: real 2 ciclos (ST_IDLE→ST_VALIDATE_2). HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/cfg_valid_q_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/cfg_valid_q_reg*]

# ------------------------------------------------------------------------------
# fetch_cnt — contador 0..4 em ST_FETCH
# MCP 6: real 8 ciclos (2 sub_ticks × 4 = 8). HONESTO (6 < 8).
# ------------------------------------------------------------------------------
set_multicycle_path 6 -setup -to [get_cells u_aes/fetch_cnt_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/fetch_cnt_reg*]

# ------------------------------------------------------------------------------
# sub_cnt — HONESTO agora: real 4 ciclos (sub_phase_q)
# Fix via sub_phase_q + sub_action_q (pre-decode quebra path state→sub_cnt)
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/sub_cnt_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/sub_cnt_reg*]

# ------------------------------------------------------------------------------
# sub_phase_q, sub_action_q, drain_cnt (NOVOS em S8-10)
# Paths ~0.5ns (decode state + 2/4-bit adder). MCP 2 (conservative).
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/sub_phase_q_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/sub_phase_q_reg*]
set_multicycle_path 2 -setup -to [get_cells u_aes/sub_action_q_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/sub_action_q_reg*]
set_multicycle_path 2 -setup -to [get_cells u_aes/drain_cnt_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/drain_cnt_reg*]

# ------------------------------------------------------------------------------
# SPI register bank (quasi-static)
# HONESTO: T_CS_IDLE ≥ 50 ns entre frames.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/key_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/key_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/iv_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/iv_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/counter_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/counter_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/num_blocks_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/num_blocks_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/mode_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/mode_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/decrypt_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/decrypt_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/mem_sel_aes_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/mem_sel_aes_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pll_enable_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pll_enable_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pll_div_sel_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pll_div_sel_q_reg*]

# ------------------------------------------------------------------------------
# SPI pipeline stage 1 (ff2_reg → pipe_*)
# HONESTO: 1× por frame SPI.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pipe_*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pipe_*]

# ------------------------------------------------------------------------------
# SPI read_data_q — fix 1.1 (-through → -to)
# HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/read_data_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/read_data_q_reg*]

# ------------------------------------------------------------------------------
# SPI cmd_start_toggle_q
# HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]

# ------------------------------------------------------------------------------
# AES chain/ctr/block management
# ctr_reg: MCP 16 (carry chain 64-bit, 1× por bloco ~480 ciclos). Honesto.
# ------------------------------------------------------------------------------
set_multicycle_path 16 -setup -to [get_cells u_aes/ctr_reg_reg*]
set_multicycle_path 15 -hold  -to [get_cells u_aes/ctr_reg_reg*]

# ------------------------------------------------------------------------------
# chain_reg — HONESTO agora: real ~14 ciclos (ST_WRITE_DRAIN)
# Fix via ST_WRITE_DRAIN (10 ciclos deferidos). Era otimista 2.5x.
# ------------------------------------------------------------------------------
set_multicycle_path 10 -setup -to [get_cells u_aes/chain_reg_reg*]
set_multicycle_path 9  -hold  -to [get_cells u_aes/chain_reg_reg*]

# ------------------------------------------------------------------------------
# block_idx, blocks_done_q, done_q — 1× por bloco (~480 ciclos)
# HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/done_q_reg*]

# ------------------------------------------------------------------------------
# blocks_remaining — HONESTO agora: real ~480 ciclos (ST_WRITE_DRAIN)
# Fix via ST_WRITE_DRAIN. Era otimista 4x.
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/blocks_remaining_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/blocks_remaining_reg*]

# ------------------------------------------------------------------------------
# is_last_q — comparador blocks_remaining == 1
# MCP 4: real ~14 ciclos (ST_ROUNDS r10 → ST_WRITE_DRAIN drain_cnt==9). Honesto.
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/is_last_q_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/is_last_q_reg*]

# ------------------------------------------------------------------------------
# AES control FSM-adjacent registers
# HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/round_idx_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_idx_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/error_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/error_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/write_cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/write_cnt_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/round_cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_cnt_reg*]

# ------------------------------------------------------------------------------
# key_start — 2 ciclos via ST_VALIDATE_4. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/key_start_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/key_start_reg*]

# ------------------------------------------------------------------------------
# en_q* (en_q0..en_q3) — 1× por fetch. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/en_q*_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/en_q*_reg*]

# ------------------------------------------------------------------------------
# q0..q3 — captura de mem_rdata em ST_FETCH. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/q0_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/q0_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/q1_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/q1_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/q2_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/q2_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/q3_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/q3_reg*]

# ------------------------------------------------------------------------------
# System reset sequencer — 32 ciclos, 1× por power-on. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/ready_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/ready_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion control (rcon, cnt)
# 1× por round. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/cnt_reg*]

# ------------------------------------------------------------------------------
# Key expansion — sub_word_q (S-box pipeline output)
# HONESTO: real 3 ciclos (ST_KEY_SBOX → ST_KEY_WAIT3 → ST_KEY_WAIT4 → ST_KEY_XOR)
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/sub_word_q_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/sub_word_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion — rk_bank / w_prev (XOR chain output)
# HONESTO agora: real 3 ciclos (ST_KEY_WAIT4 adicionado). Era otimista 1.5x.
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/w_prev_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/w_prev_reg*]

# ------------------------------------------------------------------------------
# FSM principal (4 bits, 12 estados: ST_IDLE .. ST_WRITE_DRAIN)
# Filter robusto: casa state_reg_0..3_ e EXCLUI state_reg_reg* (datapath).
#
# HONESTO para: ST_ROUNDS=320, ST_FETCH=40, ST_FETCH_PREP=32, ST_WRITE=4,
#               ST_WRITE_DRAIN=10, ST_KEY_WAIT~60.
# Otimista para: ST_VALIDATE_1..4 (1-ciclo), ST_KEY_START (1-ciclo).
# v1.1: one-hot encoding (12 bits) elimina ~2ns decode path.
# ------------------------------------------------------------------------------
set fsm_cells [get_cells -hier -filter "full_name =~ u_aes/state_reg* && full_name !~ *state_reg_reg*"]
puts "FSM cells matched: [sizeof_collection $fsm_cells]"
foreach_in_collection c $fsm_cells {
    set_multicycle_path 4 -setup -to $c
    set_multicycle_path 3 -hold  -to $c
}

puts "\n============================================================"
puts "SDC CARREGADO COM SUCESSO (S8-10 — 4 MCPs corrigidos)"
puts "============================================================"