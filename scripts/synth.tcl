# ============================================================
# Script de S8-7 - Síntese Lógica com correção de timing
# ============================================================
# Mudanças vs. S8-5:
#   - set_svf (comando real) em vez de set_app_var svf
#   - Remove sh_log_file (o log é capturado pelo tee do Makefile)
#   - Escapa colchetes em puts (evita erro 'unknown command')
#   - set_dont_touch com wildcard para a memória parametrizada
#   - report_constraint com catch (evita erro quando não há violações)
#   - change_names antes do write (limpa warnings VO-1)
#   - Exporta também .ddc para inspeção posterior
# ============================================================

# 0. Setup inicial
if {![file exists ./syn]} { file mkdir ./syn }
remove_design -all

# 1. SVF para verificação formal (comando, não variável)
set_svf ./syn/minisoc_top.svf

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

# 4. Proteção dos blackboxes (wildcard essencial para a memória)
puts "\n============================================================"
puts "APLICANDO DONT_TOUCH NOS BLACKBOXES..."
puts "============================================================"
set_dont_touch [get_designs *minisoc_memory*]
set_dont_touch [get_designs *minisoc_pll_mock*]

# 5. Constraints (clocks, I/O, CDC e MCPs)
puts "\n============================================================"
puts "CARREGANDO SDC..."
puts "============================================================"
source ./scripts/constraints.sdc


# # >>> W10-02: debug de nomes das células one-hot (remover após confirmar)
puts "=== DEBUG W10-02: células state_oh ==="
foreach_in_collection c [get_cells -hier -filter "full_name =~ *state_oh*"] {
    puts "  [get_attribute $c full_name]"
}

# 6. Síntese
puts "\n============================================================"
puts "INICIANDO COMPILE_ULTRA..."
puts "============================================================"
compile_ultra

# 7. Relatórios
puts "\n============================================================"
puts "GERANDO RELATORIOS..."
puts "============================================================"
report_area -hierarchy                  > ./syn/area_pos.rpt
report_timing -max_paths 10             > ./syn/timing_relatorio.rpt
report_power                            > ./syn/power.rpt

catch { report_constraint -all_violators -nosplit > ./syn/setup_violations.rpt }
catch { report_timing -delay_type min -max_paths 20 > ./syn/hold_violations.rpt }

# 8. Limpa nomes (evita warnings VO-1 no write)
change_names -rules verilog -hierarchy

# 9. Netlist final
write -format verilog -hierarchy -output ./syn/minisoc_top_syn.v
write -format ddc     -hierarchy -output ./syn/minisoc_top_syn.ddc

# 9. Netlist final
write -format verilog -hierarchy -output ./syn/minisoc_top_syn.v
write -format ddc     -hierarchy -output ./syn/minisoc_top_syn.ddc

# >>> W10-04: SDF para gate-level simulation (VCS)
write_sdf -version 2.1 -context verilog -load_delay cell ./syn/minisoc_top_syn.sdf

# 10. Fechamento do SVF (recomendado para formal)
set_svf -off

puts "\n============================================================"
puts "SINTESE CONCLUIDA COM SUCESSO!"
puts "============================================================"