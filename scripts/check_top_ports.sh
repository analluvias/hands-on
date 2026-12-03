#!/usr/bin/env bash
# =============================================================================
# check_top_ports.sh — verifica que minisoc_top.sv expõe EXATAMENTE as
# portas de §3 do Block Guide (Issue 7, Semana 7).
#
# Uso: ./scripts/check_top_ports.sh
# Saída: diff textual. Código 0 = ok, !=0 = divergência.
# =============================================================================

set -u
TOP_FILE="rtl/minisoc_top/minisoc_top.sv"

if [ ! -f "$TOP_FILE" ]; then
    echo "ERRO: $TOP_FILE não encontrado"
    exit 1
fi

# Extrai as portas da declaração do módulo (entre '(' e ')')
# Assume uma porta por linha, formato: [input|output] [logic] [range] nome,
awk '/^module minisoc_top \(/{flag=1; next} /^\);/{flag=0} flag' "$TOP_FILE" \
    | grep -oE '(input|output)[[:space:]]+(logic[[:space:]]+)?(\[[0-9]+:[0-9]+\][[:space:]]+)?[a-zA-Z_][a-zA-Z0-9_]*' \
    | sed -E 's/  +/ /g' \
    | awk '{
        dir=$1; name="";
        for (i=2; i<=NF; i++) name=$i;
        # Remove trailing comma se houver
        gsub(",", "", name);
        printf "%-6s %s\n", dir, name
    }' \
    | sort > /tmp/_actual_ports.txt

# Lista esperada (Block Guide §3)
# ATENÇÃO: se o Block Guide usar nomes MAIÚSCULOS, ajuste aqui.
cat > /tmp/_expected_ports.txt <<'EOF'
input  clk
input  rst_n
input  spi_sclk
input  spi_cs_n
input  spi_mosi
output spi_miso
input  mem_clk
input  mem_i_data
input  mem_i_wr_en
input  mem_i_addr
output mem_o_data
EOF

sort -o /tmp/_expected_ports.txt /tmp/_expected_ports.txt

echo "=== Top-port check: $TOP_FILE ==="
echo "--- Portas encontradas ---"
cat /tmp/_actual_ports.txt
echo "--- Esperado (§3) ---"
cat /tmp/_expected_ports.txt
echo "--- Diff ---"
if diff -u /tmp/_expected_ports.txt /tmp/_actual_ports.txt; then
    echo "=== OK: top-port list confere com §3 ==="
    exit 0
else
    echo "=== FALHA: divergência no port-list ==="
    exit 1
fi