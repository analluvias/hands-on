# ============================================================
# Script de Teste de SDC (S8-2 e S8-3)
# Valida os clocks e constraints sem rodar compile_ultra
# ============================================================

# 1. Cria a pasta de saída se não existir
if {![file exists ./syn]} { file mkdir ./syn }

# 2. Carrega as bibliotecas
source ./scripts/.synopsys_dc.setup

# 3. Analisa o RTL
# NOTA: Estamos lendo os arquivos originais da memória e PLL (não os blackboxes ainda)
puts "\n[TEST_SDC] Analisando RTL..."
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
puts "\n[TEST_SDC] Elaborando e Linkando..."
elaborate minisoc_top -architecture verilog -library WORK
link

# 5. Carrega o SDC
puts "\n[TEST_SDC] Lendo constraints.sdc..."
source ./scripts/constraints.sdc

# 6. Gera relatórios de validação
puts "\n[TEST_SDC] Gerando relatorios de validacao..."
report_clocks > ./syn/clocks.rpt
check_timing > ./syn/check_timing.rpt

puts "\n============================================================"
puts "VALIDACAO CONCLUIDA. Verifique os arquivos em ./syn/"
puts "============================================================"