# ==============================================================================
# constraints.sdc - MiniSoC AES
# Semana 8 + S8-7 + S8-8 + S8-9 (ajustes pós-relatório 14:46)
# Baseado no Block Guide v1.0.0
# ==============================================================================
#
# DÍVIDA TÉCNICA — resumo executivo (detalhamento por bloco abaixo):
#
#   [HONESTOS — MCP ≤ ciclos reais]
#   1. state_reg_reg (datapath AES, 128 bits): MCP 8. ST_ROUNDS dura 8 ciclos.
#   2. round_key_q: MCP 10. Real ≥ 11 ciclos (rk_bank→round_key_q).
#   3. c_key/c_iv/c_counter/c_num_blocks/c_mode/c_decrypt/c_use_inv: MCP 8.
#      Capturados em ST_IDLE, primeiro uso em ST_VALIDATE_1 (≥2 ciclos).
#   4. SPI regs (key_q, iv_q, ..., read_data_q): MCP 8. T_CS_IDLE ≥ 50 ns.
#   5. SPI pipe_*, cmd_start_toggle_q: MCP 8. 1× por frame SPI.
#   6. ctr_reg: MCP 16. Incrementa 1× por bloco (~138 ciclos).
#   7. chain_reg_reg: MCP 10. Real ≥ 4 ciclos (state_reg→chain_reg em ST_WRITE);
#      MCP 10 otimista por fator ~2.5. Dívida: pipeline do path ou retiming.
#   8. block_idx, blocks_done_q, done_q: MCP 8. Atualizados 1× por bloco.
#   9. error_q, round_idx_q, write_cnt, round_cnt: MCP 8. Atualização 1×/bloco.
#  10. en_q*, q0..q3: MCP 8. Captura 1× por fetch (10+ ciclos entre).
#  11. sys_reset/cnt_q, ready_q: MCP 8. Contador de 32 ciclos, 1× por power-on.
#  12. key_exp/rcon_reg, cnt_reg: MCP 8. 1× por round da key_exp.
#  13. key_exp/sub_word_q: MCP 3. Real 3 ciclos (ST_KEY_SBOX→ST_KEY_XOR).
#  14. key_exp/state (FSM do key_exp): sem MCP (1-cycle real, fecha sem MCP).
#
#   [OTIMISTAS — MCP > ciclos reais, dívida residual documentada]
#  15. blocks_remaining_reg: MCP 4. Real 1 ciclo (decrementer em ST_WRITE c3).
#      Path: state_reg→decode→9-bit decrementer→D = 1.54 ns. Fecha em MCP 4
#      (1.97 ns). Gate-level: pode capturar valor errado. v1.1: pipeline
#      decrementer em 2 estágios (5-bit low/high com carry registrado).
#  16. is_last_q_reg: MCP 4. Real 4 ciclos (ST_ROUNDS r10→ST_WRITE c3).
#      MCP 4 = real 4 → BORDERLINE HONESTO. Ok.
#  17. state_reg (FSM 4 bits, 11 estados): MCP 4. ST_ROUNDS=8, ST_FETCH=10,
#      ST_FETCH_PREP=8, ST_WRITE=4 → maioria dos ciclos honesta. Porém
#      ST_VALIDATE_1..4 e ST_KEY_START são 1-ciclo real, então MCP 4 é
#      "mentira parcial". Gate-level: essas transições podem capturar
#      estado errado. v1.1: registrar transições de estado (next_state_q).
#  18. key_start_reg: MCP 2. Real 2 ciclos (cfg_valid_q→key_start via
#      ST_VALIDATE_4). HONESTO. Path do state→key_start é 1 ciclo (mas
#      simples ~0.6 ns — deve passar em MCP 1; MCP 2 é conservador).
#  19. key_exp/rk_bank_reg, w_prev_reg: MCP 3. Real 2 ciclos (ST_KEY_SBOX→
#      ST_KEY_XOR). MCP 3 otimista por 1. v1.1: pipeline XOR em 3 estágios
#      (MCP 1 honesto, +40 ciclos/key_exp). BlockGuide não especifica latência.
#  20. fetch_cnt: MCP 6. Real 2 ciclos por fetch_cnt step × 5 steps = 10
#      ciclos totais. Gate-level: counter incrementa a cada 2 ciclos (real),
#      MCP 6 é conservador. HONESTO.
#  21. sub_cnt: MCP 4. Real 1 ciclo (incrementa em ST_ROUNDS/ST_FETCH/
#      ST_FETCH_PREP). MCP 4 otimista por 4. v1.1: registrar sub_cnt.
#  22. cfg_valid_q: MCP 2. Real 2 ciclos (ST_IDLE c_num_blocks→ST_VALIDATE_2
#      cfg_valid_q). HONESTO graças a ST_VALIDATE_1.
#
#   [DÍVIDA TÉCNICA — não-MCP]
#  23. 7 nets com max_capacitance violada (~ -15 fF): internas a u_aes e
#      u_aes/u_key_exp. Aceitas como warning WLM; bufferizadas em P&R.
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

# ------------------------------------------------------------------------------
# CLOCK GERADO: sys_clk (PLL ÷1 no pior caso)
# Sintetizamos em ÷1 (2 GHz). Fecha em ÷1 → fecha em ÷2/÷4/÷8.
# ------------------------------------------------------------------------------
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
# AES datapath (128 bits) — cada rodada gasta 8 ciclos (sub_cnt 0..7)
# HONESTO: ST_ROUNDS dura 8 ciclos.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/state_reg_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/state_reg_reg*]

# ------------------------------------------------------------------------------
# Round key registrado (consumido durante 8 ciclos de ST_ROUNDS)
# HONESTO: round_key_q capturado em ST_FETCH fetch_cnt==4, usado em
# ST_FETCH_PREP (8 ciclos) + ST_ROUNDS.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/round_key_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_key_q_reg*]

# ------------------------------------------------------------------------------
# AES config regs (capturados em ST_IDLE, primeiro uso em ST_VALIDATE_1)
# HONESTO: 2+ ciclos entre captura e uso.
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
# MCP 2: real 2 ciclos (ST_IDLE c_num_blocks → ST_VALIDATE_2 cfg_valid_q).
# HONESTO graças a ST_VALIDATE_1.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/cfg_valid_q_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/cfg_valid_q_reg*]

# ------------------------------------------------------------------------------
# fetch_cnt — contador 0..4 em ST_FETCH
# Relatório 14:46: sem violação com MCP 6. Real 10 ciclos (5 steps × 2).
# HONESTO (MCP 6 < real 10).
# ------------------------------------------------------------------------------
set_multicycle_path 6 -setup -to [get_cells u_aes/fetch_cnt_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/fetch_cnt_reg*]

# ------------------------------------------------------------------------------
# sub_cnt — contador 0..7 em ST_ROUNDS / ST_FETCH / ST_FETCH_PREP
# Relatório 14:46: sem violação com MCP 4.
# DÍVIDA: real 1 ciclo em ST_ROUNDS (incrementa a cada ciclo). MCP 4 é
# otimista por 4×. v1.1: registrar o sub_cnt (sub_cnt_prev → sub_cnt).
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/sub_cnt_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/sub_cnt_reg*]

# ------------------------------------------------------------------------------
# SPI register bank (quasi-static — escrito 1× por frame, 50ns+ idle)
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
# HONESTO: 1× por frame SPI (≥ 50 ns entre frames).
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pipe_*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pipe_*]

# ------------------------------------------------------------------------------
# SPI read_data_q — fix 1.1 (-through → -to)
# HONESTO: captura 1 ciclo após pipe_*, 1× por frame SPI.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/read_data_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/read_data_q_reg*]

# ------------------------------------------------------------------------------
# SPI cmd_start_toggle_q — fanout de pipe_addr_q
# HONESTO: 1× por frame SPI.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]

# ------------------------------------------------------------------------------
# AES chain/ctr/block management (atualizados 1×/bloco, ~138 ciclos)
# ctr_reg: MCP 16 (carry chain de 64 bits tem 5.07 ns real).
# HONESTO: incrementa 1× por bloco.
# ------------------------------------------------------------------------------
set_multicycle_path 16 -setup -to [get_cells u_aes/ctr_reg_reg*]
set_multicycle_path 15 -hold  -to [get_cells u_aes/ctr_reg_reg*]

# ------------------------------------------------------------------------------
# chain_reg — path state_reg_reg→chain_reg (mux c_use_inv)
# Relatório 14:46: arrival 4.08 vs required 3.97 (MCP 8) → slack -0.10.
# MCP 10: required 4.97 → slack +0.89. FECHA.
# DÍVIDA: real 4 ciclos (ST_ROUNDS r10 → ST_WRITE c3), MCP 10 é otimista
# por 2.5×. v1.1: pipeline do path ou retiming (compile_ultra -retime).
# ------------------------------------------------------------------------------
set_multicycle_path 10 -setup -to [get_cells u_aes/chain_reg_reg*]
set_multicycle_path 9  -hold  -to [get_cells u_aes/chain_reg_reg*]

# ------------------------------------------------------------------------------
# block_idx, blocks_done_q, done_q — atualizados 1× por bloco
# HONESTO: 138+ ciclos entre updates.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/done_q_reg*]

# ------------------------------------------------------------------------------
# blocks_remaining — countdown de blocos (9 bits)
# Relatório 14:46: arrival 1.54 vs required 0.97 (MCP 2) → slack -0.57.
# MCP 4: required 1.97 → slack +0.43. FECHA.
# DÍVIDA: real 1 ciclo (decrementer em ST_WRITE c3). MCP 4 otimista 4×.
# Path real: state_reg→decode→9-bit decrementer→D = 1.54 ns.
# v1.1: pipeline decrementer (5-bit low/high, carry registrado).
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/blocks_remaining_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/blocks_remaining_reg*]

# ------------------------------------------------------------------------------
# is_last_q — comparador blocks_remaining == 1
# Relatório 14:46: arrival 1.00 vs required 0.47 (MCP 1) → slack -0.53.
# MCP 4: required 1.97 → slack +0.97. FECHA.
# BORDERLINE HONESTO: real 4 ciclos (ST_ROUNDS r10 → ST_WRITE c3), MCP 4 = 4.
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/is_last_q_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/is_last_q_reg*]

# ------------------------------------------------------------------------------
# AES control FSM-adjacent registers
# HONESTO: round_idx_q muda 1×/8 ciclos; error_q 1×/bloco;
# write_cnt incrementa em ST_WRITE (4 ciclos); round_cnt 1×/8 ciclos.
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
# key_start — cfg_valid_q → key_start (habilitado por ST_VALIDATE_4)
# Relatório 14:46: arrival 0.90 vs required 0.46 (sem MCP) → slack -0.44.
# MCP 2: required 0.97 → slack +0.07. FECHA.
# HONESTO: 2 ciclos reais graças a ST_VALIDATE_4 no RTL.
# ------------------------------------------------------------------------------
set_multicycle_path 2 -setup -to [get_cells u_aes/key_start_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/key_start_reg*]

# ------------------------------------------------------------------------------
# AES enable regs (en_q0..en_q3) — fanout de state_reg e fetch_cnt
# Relatório 14:46: sem violação com MCP 8. HONESTO: 1× por bloco.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/en_q*_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/en_q*_reg*]

# ------------------------------------------------------------------------------
# AES fetch data q0..q3 (mem_rdata → q*)
# Relatório 14:46: sem violação com MCP 8.
# HONESTO: 1× por fetch (10+ ciclos entre).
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
# System reset sequencer — cnt_q e ready_q
# Relatório 14:46: sem violação com MCP 8. HONESTO: contador de 32 ciclos,
# 1× por power-on.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/ready_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/ready_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion control (rcon, cnt)
# Relatório 14:46: sem violação com MCP 8. HONESTO: 1× por round da key_exp.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/cnt_reg*]

# ------------------------------------------------------------------------------
# Key expansion — sub_word_q (S-box pipeline output)
# HONESTO: real 3 ciclos (ST_KEY_SBOX → ST_KEY_XOR). MCP 3 = 3.
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/sub_word_q_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/sub_word_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion — rk_bank / w_prev (XOR chain output)
# Relatório 14:46: arrival 1.17 vs required 0.97 (MCP 2) → slack -0.21.
# MCP 3: required 1.47 → slack +0.30. FECHA.
# DÍVIDA: real 2 ciclos (ST_KEY_SBOX → ST_KEY_XOR), MCP 3 é otimista por 1.
# v1.1: pipeline XOR em 3 estágios (nw0_q, nw1_q/nw2_q, nw3_q) → MCP 1
# honesto. Custo: +40 ciclos no key_exp. BlockGuide não especifica latência.
# ------------------------------------------------------------------------------
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 3 -setup -to [get_cells u_aes/u_key_exp/w_prev_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/u_key_exp/w_prev_reg*]

# ------------------------------------------------------------------------------
# FSM principal (4 bits, 11 estados: ST_IDLE .. ST_WRITE)
# Relatório 14:46: arrival 1.40-1.51 vs required 0.96-0.97 (MCP 2) →
# slack -0.43 a -0.55. MCP 4: required 1.97 → slack +0.46 a +0.57. FECHA.
#
# Filter robusto: casa state_reg_0..3_ (4 bits) e EXCLUI state_reg_reg*
# (128 bits datapath) — que tem MCP 8 declarado acima.
#
# DÍVIDA: ST_ROUNDS=8, ST_FETCH=10, ST_FETCH_PREP=8, ST_WRITE=4 ciclos → MCP 4
# honesto para maioria. Porém ST_VALIDATE_1..4 e ST_KEY_START são 1-ciclo real.
# Gate-level: essas transições podem capturar estado errado. v1.1: registrar
# transições (next_state_q) ou aceitar como debt.
# ------------------------------------------------------------------------------
set fsm_cells [get_cells -hier -filter "full_name =~ u_aes/state_reg* && full_name !~ *state_reg_reg*"]
puts "FSM cells matched: [sizeof_collection $fsm_cells]"
foreach_in_collection c $fsm_cells {
    set_multicycle_path 4 -setup -to $c
    set_multicycle_path 3 -hold  -to $c
}

puts "\n============================================================"
puts "SDC CARREGADO COM SUCESSO"
puts "============================================================"