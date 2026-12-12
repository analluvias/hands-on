# ============================================================
# Script de S8-5 - Síntese Lógica (Baseline)
# ============================================================
if {![file exists ./syn]} { file mkdir ./syn }
set_app_var sh_log_file "./syn/dc_shell.log"
set_app_var svf "./syn/minisoc_top.svf"
remove_design -all
source ./scripts/.synopsys_dc.setup

# 3. Analisa o RTL (CAMINHOS DOS BLACKBOXES)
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
    ./rtl_bb/minisoc_memory_bb.v \
    ./rtl_bb/minisoc_pll_mock_bb.v \
    ./rtl/minisoc_spi/minisoc_spi_rx.sv \
    ./rtl/minisoc_spi/minisoc_spi_tx.sv \
    ./rtl/minisoc_spi/minisoc_spi_core.sv \
    ./rtl/minisoc_spi/minisoc_spi.sv \
    ./rtl/minisoc_top/minisoc_sys_reset.sv \
    ./rtl/minisoc_top/minisoc_top.sv \
]

elaborate minisoc_top -architecture verilog -library WORK
link

# PROTEÇÃO DE BLACKBOX (S8-4)
puts "\n[PROTECAO] Aplicando dont_touch nos Blackboxes..."
set_dont_touch [get_designs minisoc_memory]
set_dont_touch [get_designs minisoc_pll_mock]

# Carrega constraints
source ./scripts/constraints.sdc

# SÍNTESE REAL
puts "\n============================================================"
puts "INICIANDO COMPILE_ULTRA..."
puts "============================================================"
compile_ultra

# Relatórios
report_area -hierarchy > ./syn/area_pos.rpt
report_timing > ./syn/timing_relatorio.rpt
report_power > ./syn/power.rpt
report_constraint -all_violators -check_type setup > ./syn/setup_violations.rpt

# Exporta netlist
write -format verilog -hierarchy -output ./syn/minisoc_top_syn.v

puts "\n============================================================"
puts "SÍNTESE CONCLUÍDA COM SUCESSO!"
puts "============================================================"