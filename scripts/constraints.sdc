# ==============================================================================
# constraints.sdc - MiniSoC AES (S8-2 e S8-3)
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
# O PLL está configurado por padrão para dividir por 2 (1.0 GHz).
# Se o instrutor exigir outra divisão, mude o -divide_by (ex: 4 para 500 MHz).
# O pino 'sys_clk' é a saída do blackbox minisoc_pll_mock.
# ------------------------------------------------------------------------------
create_generated_clock -name sys_clk \
    -source [get_ports clk] \
    -divide_by 2 \
    [get_pins u_pll/sys_clk]

# ==============================================================================
# 3. GRUPOS ASSÍNCRONOS (S8-2)
# O SPI e a Memória Externa são domínios assíncronos em relação ao clk/sys_clk.
# ==============================================================================
set_clock_groups -asynchronous \
    -group {clk sys_clk} \
    -group {spi_sclk} \
    -group {mem_clk}

# ==============================================================================
# 4. I/O DELAYS (S8-3)
# ==============================================================================
# --- Interface SPI ---
# Assumindo um atraso de board/externo padrão (ex: 2ns)
set_input_delay  -clock spi_sclk 2.0 [get_ports spi_cs_n]
set_input_delay  -clock spi_sclk 2.0 [get_ports spi_mosi]
set_output_delay -clock spi_sclk 2.0 [get_ports spi_miso]

# --- Interface de Memória Externa ---
# Assumindo um atraso de board/externo padrão (ex: 1ns)
set_input_delay  -clock mem_clk 1.0 [get_ports mem_i_data]
set_input_delay  -clock mem_clk 1.0 [get_ports mem_i_addr]
set_input_delay  -clock mem_clk 1.0 [get_ports mem_i_wr_en]
set_output_delay -clock mem_clk 1.0 [get_ports mem_o_data]
set_input_delay 0.0 -clock clk [get_ports rst_n]

# ==============================================================================
# 5. EXCEÇÕES E CDC (S8-3)
# ==============================================================================
# Reset global é assíncrono
set_false_path -from [get_ports rst_n]

# Crossing: spi_sclk -> clk (frame_valid_toggle e frame_data)
set_false_path -from [get_clocks spi_sclk] -to [get_clocks clk]

# Crossing: clk -> spi_sclk (read_data)
set_false_path -from [get_clocks clk] -to [get_clocks spi_sclk]

# Crossing: clk -> sys_clk (cmd_start_toggle, cfg_key, etc.)
set_false_path -from [get_clocks clk] -to [get_clocks sys_clk]

# Crossing: sys_clk -> clk (status_busy, status_done, etc.)
set_false_path -from [get_clocks sys_clk] -to [get_clocks clk]

# A memória é um blackbox e possui contrato de ownership (sem CDC lógico)
set_false_path -from [get_clocks sys_clk] -to [get_clocks mem_clk]
set_false_path -from [get_clocks mem_clk] -to [get_clocks sys_clk]

puts "\n============================================================"
puts "SDC CARREGADO COM SUCESSO"
puts "============================================================"