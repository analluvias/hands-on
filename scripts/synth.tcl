# ============================================================
# Script de S8-1 - Elaborate e Infraestrutura
# Projeto: MiniSoC AES (Top: minisoc_top)
# ============================================================

# 1. CARREGAR CONFIGURAÇÃO
source ./.synopsys_dc.setup

# 2. LER OS ARQUIVOS RTL (Ordem de dependência: submodulos -> topo)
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

# 3. ELABORAR O DESIGN
puts "\n============================================================"
puts "ELABORANDO minisoc_top..."
puts "============================================================"
elaborate minisoc_top -architecture verilog -library WORK

# 4. LINKAR O DESIGN
# O link resolve as instâncias (garante que todos os módulos foram encontrados)
link

# 5. CHECAGEM DE DESIGN
# Verifica problemas de conectividade, múltiplos drivers, latches, etc.
check_design > ./syn/check_design_S8-1.rpt
puts "[Check Design] Relatório salvo em: ./syn/check_design_S8-1.rpt"

# 6. GERAR NETLIST NÃO MAPEADA (GTECH)
# Isso é ótimo para provar que o elaborou corretamente antes de mapear para a SAED32
write_file -format sverilog -hier -out ./syn/minisoc_top_nao_mapeado.sv
puts "[Netlist] Salvo em: ./syn/minisoc_top_nao_mapeado.sv"

# ============================================================
# FIM DA S8-1. 
# O compile_ultra e read_sdc ficam para as etapas S8-2 e S8-5.
# ============================================================
puts "\n============================================================"
puts "ELABORATE CONCLUÍDO COM SUCESSO!"
puts "============================================================"