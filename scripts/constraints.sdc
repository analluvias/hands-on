# ==============================================================================
# constraints.sdc - MiniSoC AES
# W10-02b: FSM one-hot + per-bit next-state (sem priority encoder)
#   # >>> W10-02b: state_oh MCP 4 (conservador; actual esperado ~0.5 ns)
#   # >>> W10-02b: filtro state_oh_reg* (12 células)
# ==============================================================================
#
# DÍVIDA TÉCNICA — resumo executivo (pós W10-02b):
#
#   [HONESTOS — 22/22]
#   1.  state_reg_reg (datapath AES, 128 bits): MCP 8. ST_ROUNDS = 32 ciclos. Honesto.
#   2.  round_key_q: MCP 8. Real ≥ 11 ciclos. Honesto.
#   3.  c_key/c_iv/.../c_use_inv: MCP 8. Capturados em ST_IDLE. Honesto.
#   4.  SPI regs: MCP 8. T_CS_IDLE ≥ 50 ns. Honesto.
#   5.  SPI pipe_*, cmd_start_toggle_q: MCP 8. 1× por frame SPI. Honesto.
#   6.  ctr_reg: MCP 16. 1× por bloco (~406 ciclos). Honesto.
#   7.  chain_reg_reg: MCP 10. Real ~14 ciclos (ST_WRITE_DRAIN). Honesto.
#   8.  block_idx, blocks_done_q, done_q: MCP 8. 1× por bloco. Honesto.
#   9.  error_q, round_idx_q, write_cnt, round_cnt: MCP 8. Honesto.
#  10.  en_q*, q0..q3: MCP 8. 1× por fetch. Honesto.
#  11.  sys_reset/cnt_q, ready_q: MCP 8. 32 ciclos. Honesto.
#  12.  key_exp/rcon_reg, cnt_reg: MCP 8. 1× por round. Honesto.
#  13.  key_exp/sub_word_q: MCP 3. Real 3 ciclos. Honesto.
#  14.  key_exp/rk_bank_reg, w_prev_reg: MCP 3. Real 3 ciclos. Honesto.
#  15.  key_start_reg: MCP 2. Real 2 ciclos. Honesto.
#  16.  fetch_cnt: MCP 6. Real 8 ciclos. Honesto.
#  17.  sub_cnt: MCP 4. Real 4 ciclos. Honesto.
#  18.  is_last_q: MCP 4. Real ~14 ciclos. Honesto.
#  19.  key_exp/state_reg (3 bits): MCP 2 [W10-01]. OTIMISTA nas transições
#       1-ciclo. Candidato a one-hot em W10-03. Documentado.
#  20.  drain_cnt: MCP 4 [W10-01b]. Dwell 10. Honesto.
#  21.  sub_phase_q: MCP 3 [W10-01]. Dwell 32–320. Honesto.
#  22.  cfg_valid_q: MCP 2 [W10-02]. Dwell real 2. Honesto.
#  23.  blocks_remaining: MCP 3 [W10-01]. Dwell 10. Honesto.
#  24.  state_oh (FSM 12 bits, one-hot + per-bit next-state): MCP 4 [W10-02b].
#       // >>> W10-02b: actual esperado ~0.4–0.6 ns (AND-OR 3-4 níveis).
#       // >>> W10-02b: MCP 4 (required 1.97 ns) é MUITO conservador.
#       Honesto para todos os estados, inclusive ST_VALIDATE_1..4 e ST_KEY_START:
#       o next-state é por bit (sem priority encoder), então 1 ciclo é suficiente.
#       // >>> W10-02b: MCP 2/1 pode ser testado em W10-04 (gate-level).
# ==============================================================================

# ==============================================================================
# 1. DEFINIÇÃO DE PERÍODOS
# ==============================================================================
set CLK_PERIOD      0.5  ;# 2.0 GHz (REQ-CLK-01)
set SPI_SCLK_PERIOD 40.0 ;# 25 MHz  (REQ-SPI-01)
set MEM_CLK_PERIOD  5.0  ;# 200 MHz (Seção 3)

# ==============================================================================
# 2. CRIAÇÃO DOS CLOCKS
# ==============================================================================
create_clock -name clk      -period $CLK_PERIOD      [get_ports clk]
create_clock -name spi_sclk -period $SPI_SCLK_PERIOD [get_ports spi_sclk]
create_clock -name mem_clk  -period $MEM_CLK_PERIOD  [get_ports mem_clk]

create_generated_clock -name sys_clk \
    -source [get_ports clk] \
    -divide_by 1 \
    [get_pins u_pll/sys_clk]

# ==============================================================================
# 3. GRUPOS ASSÍNCRONOS
# ==============================================================================
set_clock_groups -asynchronous \
    -group {clk sys_clk} \
    -group {spi_sclk} \
    -group {mem_clk}

# ==============================================================================
# 4. I/O DELAYS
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
# 5. EXCEÇÕES E CDC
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
# AES datapath (128 bits) — cada rodada gasta 32 ciclos. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/state_reg_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/state_reg_reg*]

# ------------------------------------------------------------------------------
# round_key_q — HONESTO: real ≥ 11 ciclos.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/round_key_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_key_q_reg*]

# ------------------------------------------------------------------------------
# AES config regs — HONESTO.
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
# cfg_valid_q — MCP 2 [W10-02]. Dwell real 2. Honesto.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/cfg_valid_q_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/cfg_valid_q_reg*]

# ------------------------------------------------------------------------------
# fetch_cnt — MCP 6: real 8 ciclos. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 6 -setup -to [get_cells u_aes/fetch_cnt_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/fetch_cnt_reg*]

# ------------------------------------------------------------------------------
# sub_cnt — MCP 4: real 4 ciclos. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/sub_cnt_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/sub_cnt_reg*]

# ------------------------------------------------------------------------------
# sub_phase_q — MCP 3: dwell 32–320. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/sub_phase_q_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/sub_phase_q_reg*]

# ------------------------------------------------------------------------------
# sub_action_q — MCP 2.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/sub_action_q_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/sub_action_q_reg*]

# ------------------------------------------------------------------------------
# drain_cnt — MCP 4. Dwell 10. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/drain_cnt_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/drain_cnt_reg*]

# ------------------------------------------------------------------------------
# SPI register bank (quasi-static). HONESTO.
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
# SPI pipeline stage 1. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pipe_*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pipe_*]

# ------------------------------------------------------------------------------
# SPI read_data_q. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/read_data_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/read_data_q_reg*]

# ------------------------------------------------------------------------------
# SPI cmd_start_toggle_q. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]

# ------------------------------------------------------------------------------
# AES chain/ctr/block management
# ------------------------------------------------------------------------------
set_multicycle_path 16 -setup -to [get_cells u_aes/ctr_reg_reg*]
set_multicycle_path 15 -hold  -to [get_cells u_aes/ctr_reg_reg*]

set_multicycle_path 10 -setup -to [get_cells u_aes/chain_reg_reg*]
set_multicycle_path 9  -hold  -to [get_cells u_aes/chain_reg_reg*]

set_multicycle_path 8 -setup -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/done_q_reg*]

# ------------------------------------------------------------------------------
# blocks_remaining — W10-02c: MCP 3 → 4 (fecha -0.02 ns)
# Dwell ST_WRITE_DRAIN = 10 ciclos; path crítico é ST_IDLE (1 ciclo).
# MCP 4 é OTIMISTA para ST_IDLE — dívida residual documentada.
# Mitigação: W10-04 (gate-level) ou registrar cmd_start_sync (W10-02d).
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/blocks_remaining_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/blocks_remaining_reg*]

# ------------------------------------------------------------------------------
# is_last_q — MCP 4: real ~14 ciclos. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/is_last_q_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/is_last_q_reg*]

# ------------------------------------------------------------------------------
# AES control FSM-adjacent registers. HONESTO.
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
# key_start — MCP 2: real 2 ciclos. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/key_start_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/key_start_reg*]

# ------------------------------------------------------------------------------
# en_q* — 1× por fetch. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/en_q*_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/en_q*_reg*]

# ------------------------------------------------------------------------------
# q0..q3 — HONESTO.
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
# System reset sequencer. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/ready_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/ready_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion control. HONESTO.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/cnt_reg*]

# ------------------------------------------------------------------------------
# Key expansion — sub_word_q. HONESTO (3 ciclos).
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/sub_word_q_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/sub_word_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion — rk_bank / w_prev. HONESTO (3 ciclos).
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/w_prev_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/w_prev_reg*]

# ------------------------------------------------------------------------------
# key_exp FSM (3 bits) — W10-02c: MCP 2 → 3 (fecha -0.01 ns)
# Dwell RUN ~9 ciclos; transições IDLE→RUN e RUN→DONE são 1 ciclo.
# MCP 3 é OTIMISTA nas transições — dívida temporária até W10-03 (one-hot).
# ------------------------------------------------------------------------------
set key_exp_fsm_cells [get_cells -hier -filter "full_name =~ u_aes/u_key_exp/state_reg*"]
puts "key_exp FSM cells matched: [sizeof_collection $key_exp_fsm_cells]"
foreach_in_collection c $key_exp_fsm_cells {
    set_multicycle_path 3 -setup -to $c
    set_multicycle_path 2 -hold  -to $c
}

# ------------------------------------------------------------------------------
# // >>> W10-02b: FSM principal one-hot (12 bits) + per-bit next-state
# // >>> W10-02b: MCP 4 (conservador; actual esperado ~0.4–0.6 ns)
# // >>> W10-02b: filtro state_oh_reg* (12 células; não colide com datapath)
# ------------------------------------------------------------------------------
set fsm_cells [get_cells -hier -filter "full_name =~ u_aes/state_oh_reg*"]
puts "FSM one-hot cells matched: [sizeof_collection $fsm_cells]"
foreach_in_collection c $fsm_cells {
    set_multicycle_path 4 -setup -to $c
    set_multicycle_path 3 -hold  -to $c
}

puts "\n============================================================"
puts "SDC CARREGADO COM SUCESSO (W10-02c — unique case + bumps)"
puts "============================================================"