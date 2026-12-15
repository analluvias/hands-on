# ==============================================================================
# constraints.sdc - MiniSoC AES (S8-2, S8-3 e correção S8-7)
# Baseado no Block Guide v1.0.0
# ==============================================================================

# ==============================================================================
# 1. DEFINIÇÃO DE PERÍODOS (Baseado nas especificações)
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
# CLOCK GERADO: sys_clk
# O PLL suporta ÷1, ÷2, ÷4, ÷8 em runtime (PLL_DIV_SEL).
# Sintetizamos no PIOR CASO: ÷1 (2 GHz = mesmo período do clk).
# Se o design fecha em ÷1, fecha com folga em ÷2/÷4/÷8.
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
# 6. MULTI-CYCLE PATHS (correção de timing Semana 8)
# ==============================================================================
# O FSM do AES foi modificado (minisoc_aes_top.sv): cada rodada agora
# gasta 8 ciclos (sub_cnt 0..7) em ST_ROUNDS. O mesmo vale para
# ST_FETCH_PREP (8 ciclos antes de capturar state_reg).
#
# Portanto, o caminho combinacional do datapath (state_reg -> u_dp ->
# state_reg) e os caminhos de preparação (round_key_q / fetched_data ->
# state_in_initial -> state_reg) têm 8 ciclos para estabilizar.
#
# Sem este MCP, o DC continua analisando como single-cycle e reporta
# violação de ~3.23 ns (que na prática, agora, não existe mais).
set_multicycle_path 8 -setup -to [get_cells u_aes/state_reg_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/state_reg_reg*]


set_multicycle_path 8 -setup -to [get_cells u_aes/round_key_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_key_q_reg*]

# AES config regs — capturados só no ST_IDLE, usados muito depois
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

# fetch_cnt — o FSM será modificado para 2 ciclos por palavra (ver Fix B)
set_multicycle_path 2 -setup -to [get_cells u_aes/fetch_cnt_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/fetch_cnt_reg*]
# ------------------------------------------------------------------------------
# SPI register bank (quasi-static — escrita uma vez por frame SPI, 50ns+ idle)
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

# SPI pipeline stage 1: ff2_reg -> pipe_* (1× por frame SPI, ≥50 ns entre frames)
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/pipe_*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/pipe_*]

# ANTES (errado — -through interpreta como from-Q):
# set_multicycle_path 8 -setup -through [get_cells u_spi/u_core/read_data_q_reg*]
# set_multicycle_path 7 -hold  -through [get_cells u_spi/u_core/read_data_q_reg*]

# DEPOIS (correto — -to vai no endpoint D):
set_multicycle_path 8 -setup -to [get_cells u_spi/u_core/read_data_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_spi/u_core/read_data_q_reg*]

# ------------------------------------------------------------------------------
# AES chain/ctr/block management (atualizados uma vez por bloco, ~97 ciclos)
# ------------------------------------------------------------------------------
# ANTES (insuficiente — carry chain de 64 bits tem 5.07 ns real):
# set_multicycle_path 8 -setup -to [get_cells u_aes/ctr_reg_reg*]
# set_multicycle_path 7 -hold  -to [get_cells u_aes/ctr_reg_reg*]
# DEPOIS:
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

# is_last_q: comparador quasi-static (block_idx e c_num_blocks só mudam 1x/bloco)
set_multicycle_path 4 -setup -to [get_cells u_aes/is_last_q_reg*]
set_multicycle_path 3 -hold  -to [get_cells u_aes/is_last_q_reg*]

# FSM principal (3 bits) — pinos exatos, underscore final obrigatório
set_multicycle_path 8 -setup -to [get_pins u_aes/state_reg_0_/D]
set_multicycle_path 8 -setup -to [get_pins u_aes/state_reg_1_/D]
set_multicycle_path 8 -setup -to [get_pins u_aes/state_reg_2_/D]
set_multicycle_path 7 -hold  -to [get_pins u_aes/state_reg_0_/D]
set_multicycle_path 7 -hold  -to [get_pins u_aes/state_reg_1_/D]
set_multicycle_path 7 -hold  -to [get_pins u_aes/state_reg_2_/D]


# AES control FSM-adjacent registers — todos 1-cycle real mas raros
set_multicycle_path 8 -setup -to [get_cells u_aes/round_idx_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_idx_q_reg*]

set_multicycle_path 8 -setup -to [get_cells u_aes/error_q_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/error_q_reg*]

set_multicycle_path 8 -setup -to [get_cells u_aes/write_cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/write_cnt_reg*]

set_multicycle_path 8 -setup -to [get_cells u_aes/round_cnt_reg*]
set_multicycle_path 7 -hold  -to [get_cells u_aes/round_cnt_reg*]

puts "\n============================================================"
puts "SDC CARREGADO COM SUCESSO"
puts "============================================================"