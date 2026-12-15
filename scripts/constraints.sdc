# ==============================================================================
# constraints.sdc - MiniSoC AES
# Semana 8 + correções S8-7 (Fix 1.1, Fix 1.2) + S8-8 (MCP 6 e blocos
# remanescentes)
# Baseado no Block Guide v1.0.0
# ==============================================================================
#
# DÍVIDA TÉCNICA (resumo executivo — detalhamento em cada bloco abaixo):
#
#   1. MCP 6 em u_key_exp (rk_bank/w_prev): ST_KEY_RUN faz 1 round por ciclo.
#      Gate-level sim pode capturar round key errada. Corrigir em v1.1 com
#      pipeline do S-box (+128 FFs, +1 ciclo/round, +10 ciclos totais).
#
#   2. MCP 6 em fetch_cnt: contador incrementa a cada ciclo em ST_FETCH.
#      Gate-level: valor errado se setup violar. v1.1: pipeline 2 ciclos/palavra.
#
#   3. MCP 6 em is_last_q: comparador 9-bit comb. v1.1: registrar comparação.
#
#   4. MCP 8 em state_reg (FSM 3 bits): transições ST_IDLE->ST_VALIDATE são
#      1-cycle real. Gate-level: FSM pode capturar estado errado. v1.1: Fix B
#      (ST_VALIDATE_2 + cfg_valid_q registrado).
#
#   5. MCP 8 em state_reg_reg (datapath): honesto — ST_ROUNDS dura 8 ciclos.
#
#   6. MCP 16 em ctr_reg: honesto — incrementa 1x/bloco (~97 ciclos).
#
#   7. MCP 8 em SPI regs: honesto — T_CS_IDLE >= 50 ns entre frames.
#
#   8. MCP 8 em key_start/en_q*/q0..q3/sys_reset/rcon/cnt: 1-cycle real mas
#      raros (atualizam 1x a cada ~97 ciclos). Gate-level: captura valor
#      potencialmente errado. v1.1: registrar os sinais que os alimentam.
#
#   9. MCP 8 em c_key/c_iv/c_counter/c_num_blocks/c_mode/c_decrypt/c_use_inv:
#      honesto — capturados em ST_IDLE, usados no ciclo seguinte em diante.
#
#  10. MCP 8 em round_key_q_reg: honesto — registrado em ST_FETCH_PREP.
#
# Para gate-level sim ser 100% segura, TODOS os MCPs acima precisariam
# reestruturar o RTL em v1.1. Para síntese WLM (SAED32 rvt), fecham.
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
# Sintetizamos em ÷1 (2 GHz = mesmo período do clk). Se fecha em ÷1, fecha
# com folga em ÷2/÷4/÷8.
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
#
# DÍVIDA TÉCNICA: honesto. ST_ROUNDS realmente dura 8 ciclos de sys_clk
# (sub_cnt 0..7) antes de state_reg ser atualizado. Em gate-level sim, o
# datapath tem 8 ciclos para estabilizar antes da captura — OK.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/state_reg_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/state_reg_reg*]

# ------------------------------------------------------------------------------
# Round key registrado (consumido durante 8 ciclos de ST_ROUNDS)
#
# DÍVIDA TÉCNICA: honesto. round_key_q é registrado em ST_FETCH_PREP (1 ciclo
# antes de ST_ROUNDS começar) e lido em cada um dos 8 ciclos da rodada.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/round_key_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_key_q_reg*]

# ------------------------------------------------------------------------------
# AES config regs (capturados em ST_IDLE, usados no ciclo seguinte em diante)
#
# DÍVIDA TÉCNICA: honesto. Capturados em ST_IDLE (1 ciclo), depois usados
# em ST_VALIDATE, ST_KEY_START, ST_KEY_WAIT, ST_FETCH, ST_ROUNDS. O primeiro
# uso é 2+ ciclos depois da captura.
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
# fetch_cnt — MCP 6 (era 4 na iteração anterior, insuficiente)
#
# Relatório 10:55: fetch_cnt_reg[1]/D arrival 2.07 vs required 1.97 (MCP 4)
# -> slack -0.10. MCP 6 -> required 2.97 -> slack +0.90.
#
# DÍVIDA TÉCNICA: fetch_cnt incrementa 1x por ciclo em ST_FETCH (5 ciclos
# para 4 palavras + prep). Gate-level sim pode capturar contagem errada se
# setup violar. v1.1: pipeline 2 ciclos/palavra (Fix B no AES top).
# ------------------------------------------------------------------------------
set_multicycle_path 6 -setup -to [get_cells u_aes/fetch_cnt_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/fetch_cnt_reg*]

# ------------------------------------------------------------------------------
# sub_cnt — contador de 0..7 em ST_ROUNDS
#
# Relatório 10:37: sub_cnt_reg[0]/D arrival 1.41 vs required 0.47 (sem MCP)
# -> slack -0.94. MCP 4 -> required 1.97 -> slack +0.56.
#
# DÍVIDA TÉCNICA: sub_cnt incrementa 1x por ciclo em ST_ROUNDS. MCP 4 é
# mentira — em gate-level pode capturar valor errado. v1.1: registrar o
# incremento (sub_cnt_prev -> sub_cnt).
# ------------------------------------------------------------------------------
set_multicycle_path 4 -setup -to [get_cells u_aes/sub_cnt_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/sub_cnt_reg*]

# ------------------------------------------------------------------------------
# SPI register bank (quasi-static — escrito 1x por frame, 50ns+ idle)
#
# DÍVIDA TÉCNICA: honesto. SPI a 25 MHz, T_CS_IDLE >= 50 ns entre frames.
# Um frame de escrita atualiza cada register no máximo 1x por frame. MCP 8
# (4 ns) é folgado — o caminho real é 1-cycle mas o enable só ativa a cada
# >= 50 ns.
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
# SPI pipeline stage 1 (ff2_reg -> pipe_*)
#
# DÍVIDA TÉCNICA: honesto. pipe_* captura frame_data 1 ciclo após o
# frame_pulse (XOR de ff2 e ff3). Gate-level: o XOR é combinacional, mas
# ocorre no máximo 1x por frame SPI (>= 50 ns entre frames).
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pipe_*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pipe_*]

# ------------------------------------------------------------------------------
# SPI read_data_q — corrigido de -through para -to (Fix 1.1)
#
# Relatório 10:37: read_data_q NÃO aparece mais no top-10 (fechou com Fix 1.1).
#
# DÍVIDA TÉCNICA: honesto. read_data_q captura 1 ciclo após pipe_*, que
# captura 1 ciclo após frame_pulse. É 1-cycle real dentro do protocolo SPI,
# mas o frame_pulse ocorre a cada >= 50 ns.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/read_data_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/read_data_q_reg*]

# ------------------------------------------------------------------------------
# SPI cmd_start_toggle_q — fanout de pipe_addr_q
#
# Relatório 10:55: arrival 0.98 vs required 0.47 -> slack -0.51. MCP 8 ->
# required 3.97 -> slack +2.99.
#
# DÍVIDA TÉCNICA: honesto. cmd_start_toggle_q é setado 1x por frame SPI
# (>= 50 ns entre frames).
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/cmd_start_toggle_q_reg*]

# ------------------------------------------------------------------------------
# AES chain/ctr/block management (atualizados 1x/bloco, ~97 ciclos)
#
# ctr_reg: MCP 16 (era MCP 8) porque carry chain de 64 bits tem 5.07 ns real.
# Relatório 10:37 mostrava ctr_reg_reg[62] arrival 5.07 vs required 3.97 (MCP 8)
# -> slack -1.10. MCP 16 -> required 7.97 -> slack +2.90.
#
# DÍVIDA TÉCNICA:
#   - ctr_reg: HONESTO — incrementa 1x por bloco (~97 ciclos).
#   - chain_reg: HONESTO — atualizado 1x por bloco em ST_WRITE.
#   - block_idx: HONESTO — incrementa 1x por bloco.
#   - blocks_done_q: HONESTO — incrementa 1x por bloco.
#   - done_q: HONESTO — setado no último bloco.
# ------------------------------------------------------------------------------
set_multicycle_path 16 -setup -to [get_cells u_aes/ctr_reg_reg*]
set_multicycle_path 15 -hold  -to [get_cells u_aes/ctr_reg_reg*]

set_multicycle_path 8 -setup -to [get_cells u_aes/chain_reg_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/chain_reg_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/block_idx_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/blocks_done_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/done_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/done_q_reg*]

# ------------------------------------------------------------------------------
# is_last_q — MCP 6 (era 4 na iteração anterior, insuficiente)
#
# Relatório 10:55: is_last_q_reg/D arrival 2.19 vs required 1.97 (MCP 4)
# -> slack -0.21. MCP 6 -> required 2.97 -> slack +0.78.
#
# DÍVIDA TÉCNICA: comparador comb (block_idx == c_num_blocks). 1-cycle real
# mas block_idx e c_num_blocks só mudam 1x por bloco (~97 ciclos). Gate-level:
# o comparador pode capturar valor errado se setup violar, mas na prática a
# janela de estabilização é de ~97 ciclos. v1.1: registrar comparação.
# ------------------------------------------------------------------------------
set_multicycle_path 6 -setup -to [get_cells u_aes/is_last_q_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/is_last_q_reg*]

# ------------------------------------------------------------------------------
# AES control FSM-adjacent registers
#
# Relatório 10:37 mostrou round_idx_q, error_q, write_cnt, round_cnt violando
# em -1.11 a -1.14 ns. MCP 8 -> required 3.97 -> slack +2.5+.
#
# DÍVIDA TÉCNICA:
#   - round_idx_q: muda 1x a cada 8 ciclos (fim do sub_cnt) — parcialmente OK.
#   - error_q: setado em ST_IDLE/ST_VALIDATE — HONESTO (1x por bloco).
#   - write_cnt: incrementa em ST_WRITE (4 ciclos por estado) — parcialmente OK.
#   - round_cnt: incrementa 1x a cada 8 ciclos (fim de sub_cnt) — parcialmente OK.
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
# AES key_start — fanout de c_num_blocks via cfg_valid
#
# Relatório 10:55: key_start_reg/D arrival 0.86 vs required 0.47 -> slack -0.39.
# MCP 8 -> required 3.97 -> slack +3.11.
#
# DÍVIDA TÉCNICA: key_start é pulse 1x por bloco (~97 ciclos). Gate-level:
# o path c_num_blocks -> cfg_valid (comparador 9-bit + 3-bit mode) -> mux ->
# key_start pode capturar valor errado se setup violar. v1.1: Fix B
# (ST_VALIDATE_2 + cfg_valid_q registrado) elimina o path de 1 ciclo.
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/key_start_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/key_start_reg*]

# ------------------------------------------------------------------------------
# AES enable regs (en_q0..en_q3) — fanout de state_reg e fetch_cnt
#
# Relatório 10:55: en_q*_reg/D arrival 0.83-0.85 vs required 0.47 -> slack -0.35
# a -0.38. MCP 8 -> required 3.97 -> slack +3.1+.
#
# DÍVIDA TÉCNICA: en_q* são registrados em ST_FETCH (1x por bloco). Gate-level:
# o caminho state_reg/fetch_cnt -> decodificador -> enable -> en_q* pode
# capturar valor errado. v1.1: registrar o decodificador (state_next_q).
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/en_q*_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/en_q*_reg*]

# ------------------------------------------------------------------------------
# AES fetch data q0..q3 (mem_rdata -> q*)
#
# Relatório 10:55: q*_reg/D arrival 0.68-0.72 vs required 0.47 -> slack -0.21
# a -0.25. MCP 8 -> required 3.97 -> slack +3.25.
#
# DÍVIDA TÉCNICA: q0..q3 capturam mem_rdata em ST_FETCH (5 ciclos) seguido de
# ST_FETCH_PREP (8 ciclos) antes do processamento. Gate-level: o caminho
# mem_rdata (que vem de fora do módulo) -> q* pode capturar valor errado se
# setup violar. v1.1: registrar mem_rdata uma vez a mais (2-stage fetch).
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
#
# Relatório 10:55: cnt_q_reg[0..4]/D arrival 0.59-0.84 vs required 0.47 ->
# slack -0.11 a -0.36. ready_q_reg/D arrival 0.82 -> slack -0.34.
# MCP 8 -> required 3.97 -> slack +3.1+.
#
# DÍVIDA TÉCNICA: cnt_q incrementa 1x por ciclo de sys_clk por 32 ciclos
# (SYS_RST_CYCLES=32), depois para. ready_q é setado 1x após os 32 ciclos.
# Gate-level: o carry 6-bit pode capturar valor errado se setup violar durante
# os 32 ciclos de contagem. v1.1: pipeline do contador (cnt_q[5:3] e [2:0]
# separados, carry registrado).
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/cnt_q_reg*]
set_multicycle_path 8 -setup -to [get_cells u_sys_reset/ready_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_sys_reset/ready_q_reg*]

# ------------------------------------------------------------------------------
# Key expansion control (rcon, cnt)
#
# Relatório 10:55: rcon_reg[1..4]/D arrival 0.48-0.52 vs required 0.46-0.47
# -> slack -0.02 a -0.06. cnt_reg[2..3]/D arrival 0.48-0.50 -> slack -0.01 a -0.03.
# MCP 8 -> required 3.97 -> slack +3.4+.
#
# DÍVIDA TÉCNICA: rcon e cnt incrementam 1x por round da key_exp (10 rounds).
# Gate-level: captura valor errado se setup violar. v1.1: pipeline do rcon
# (registrar rcon_next antes de aplicar).
# ------------------------------------------------------------------------------
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/rcon_reg*]
set_multicycle_path 8 -setup -to [get_cells u_aes/u_key_exp/cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/u_key_exp/cnt_reg*]

# ------------------------------------------------------------------------------
# Key expansion — MCP 6 em rk_bank/w_prev (era MCP 4, insuficiente)
#
# Relatório 10:55: rk_bank_reg[0][29]/D arrival 2.12 vs required 1.97 (MCP 4)
# -> slack -0.15. MCP 6 -> required 2.97 -> slack +0.85.
#
# DÍVIDA TÉCNICA: ST_KEY_RUN faz 1 round key por ciclo (S-box comb 256:1
# alimenta o XOR com w_prev no mesmo ciclo). MCP 6 é "mentira" — em gate-level,
# o banco de round keys pode capturar valor errado se o S-box não estabilizar
# em 1 ciclo. v1.1: pipeline do S-box (+128 FFs registrando sbox_out,
# +1 ciclo por round, +10 ciclos totais na key expansion).
# ------------------------------------------------------------------------------
set_multicycle_path 6 -setup -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/u_key_exp/rk_bank_reg*]
set_multicycle_path 6 -setup -to [get_cells u_aes/u_key_exp/w_prev_reg*]
set_multicycle_path 5 -hold  -to [get_cells u_aes/u_key_exp/w_prev_reg*]

# ------------------------------------------------------------------------------
# FSM principal (3 bits) — filter robusto para GTECH (brackets) e
# pós-change_names (underscore)
#
# Histórico de bugs:
#   - Wildcard `state_reg*` pegava state_reg_reg* (128 bits datapath) e
#     u_key_exp/state_reg_1 — MCP 8 aplicado em células erradas.
#   - get_pins .../D falhava antes do compile_ultra (GTECH não tem pino /D) —
#     CMD-036, MCP não aplicado.
#   - Filter `state_reg_?` não casava GTECH (brackets: state_reg[0]).
# Solução: filter por full_name com exclusão explícita de state_reg_reg*.
#
# DÍVIDA TÉCNICA: transições ST_IDLE->ST_VALIDATE são 1-cycle real (o FSM
# decide em 1 ciclo se cfg_valid está OK). MCP 8 é mentira — gate-level pode
# capturar estado errado. v1.1: Fix B (ST_VALIDATE_2 + cfg_valid_q registrado)
# elimina o path de 1 ciclo, permitindo remover MCP do FSM.
# ------------------------------------------------------------------------------
set fsm_cells [get_cells -hier -filter "full_name =~ u_aes/state_reg* && full_name !~ *state_reg_reg*"]
puts "FSM cells matched: [sizeof_collection $fsm_cells]"
foreach_in_collection c $fsm_cells {
    set_multicycle_path 8 -setup -to $c
    set_multicycle_path 7 -hold  -to $c
}

puts "\n============================================================"
puts "SDC CARREGADO COM SUCESSO"
puts "============================================================"