# ============================================================
# Script de S8-1 - Elaborate e Infraestrutura
# Projeto: MiniSoC AES (Top: minisoc_top)
# ============================================================

# 1. CRIAR PASTA DE SAÍDA (Evita erro de redirect)
if {![file exists ./syn]} {
    file mkdir ./syn
}

# 2. CARREGAR CONFIGURAÇÃO (Agora apontando para a pasta /scripts)
if {[file exists ./scripts/.synopsys_dc.setup]} {
    source ./scripts/.synopsys_dc.setup
} else {
    puts "ERRO: ./scripts/.synopsys_dc.setup nao encontrado!"
    puts "Certifique-se de que o arquivo esta na pasta /scripts."
}

# 3. LER OS ARQUIVOS RTL (Ordem de dependência: submodulos -> topo)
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

# 4. ELABORAR O DESIGN
puts "\n============================================================"
puts "ELABORANDO minisoc_top..."
puts "============================================================"
elaborate minisoc_top -architecture verilog -library WORK

# 5. LINKAR O DESIGN
link

# 6. CHECAGEM DE DESIGN
check_design > ./syn/check_design_S8-1.rpt
puts "\[Check Design\] Relatorio salvo em: ./syn/check_design_S8-1.rpt"

# 7. GERAR NETLIST NÃO MAPEADA (GTECH)
write_file -format sverilog -hier -out ./syn/minisoc_top_nao_mapeado.sv
puts "\[Netlist\] Salvo em: ./syn/minisoc_top_nao_mapeado.sv"

# ============================================================
# FIM DA S8-1. 
# ============================================================
puts "\n============================================================"
puts "ELABORATE CONCLUIDO COM SUCESSO!"
puts "============================================================"