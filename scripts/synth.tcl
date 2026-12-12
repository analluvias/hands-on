# ============================================================
# Script de S8-1 - Elaborate e Infraestrutura
# Projeto: MiniSoC AES (Top: minisoc_top)
# ============================================================

# 0. Cria a pasta de saída
if {![file exists ./syn]} {
    file mkdir ./syn
}

# 1. Redireciona logs (evita sujeira na raiz)
set_app_var sh_log_file "./syn/dc_shell.log"
set_app_var svf "./syn/minisoc_top.svf"
remove_design -all

# 2. Carrega configuração
source ./scripts/.synopsys_dc.setup

# 3. Analisa o RTL
puts "\n============================================================"
puts "ANALISANDO RTL..."
puts "============================================================"

analyze -format sverilog [list \
    ./rtl/minisoc_aes/minisoc_aes_add_round_key.sv \
    ./rtl/minisoc_aes/minisoc_aes_sbox.sv \
    ./rtl/minisoc_aes/minisoc_aes_inv_sbox.sv \
    ./rtl/minisoc_aes/minisoc_aes_sub_bytes.sv \
    ./rtl/minisoc_aes/minisoc_aes_inv_sub_bytes.sv \
    ./rtl/minisoc_aes/minisoc_aes_shift_rows.sv \
    ./rtl/minisoc_aes/minisoc_aes_inv_shift_rows.sv \
    ./rtl/minisoc_aes/minisoc_aes_mix_columns.sv \
    ./rtl/minisoc_aes/minisoc_aes_inv_mix_columns.sv \
    ./rtl/minisoc_aes/minisoc_aes_dp.sv \
    ./rtl/minisoc_aes/minisoc_aes_key_exp.sv \
    ./rtl/minisoc_aes/minisoc_aes_top.sv \
    ./rtl/minisoc_mem/minisoc_mem_mux.sv \
    ./rtl/minisoc_mem/minisoc_memory.sv \
    ./rtl/minisoc_pll/minisoc_pll_mock.sv \
    ./rtl/minisoc_spi/minisoc_spi_rx.sv \
    ./rtl/minisoc_spi/minisoc_spi_tx.sv \
    ./rtl/minisoc_spi/minisoc_spi_core.sv \
    ./rtl/minisoc_spi/minisoc_spi.sv \
    ./rtl/minisoc_top/minisoc_sys_reset.sv \
    ./rtl/minisoc_top/minisoc_top.sv \
]

# 4. Elabora e Linka
puts "\n============================================================"
puts "ELABORANDO minisoc_top..."
puts "============================================================"
elaborate minisoc_top -architecture verilog -library WORK
link

# 5. Checagem de Design
check_design > ./syn/check_design_S8-1.rpt
puts "\[Check Design\] Relatorio salvo em: ./syn/check_design_S8-1.rpt"

# 6. Exporta netlist GTECH (Não Mapeada)
write_file -format verilog -hier -out ./syn/minisoc_top_nao_mapeado.v
puts "\[Netlist\] Salvo em: ./syn/minisoc_top_nao_mapeado.v"

puts "\n============================================================"
puts "ELABORATE CONCLUIDO COM SUCESSO!"
puts "============================================================"