#!/bin/bash
# =============================================================================
# W10-04: gate-level simulation com SDF (VCS) 
#   - Remove os 2 blackboxes (minisoc_memory_*, minisoc_pll_mock) do netlist
#   - Compila os modelos comportamentais (memória + PLL) + wrapper da memória
#   - Anota SDF no DUT (u_dut) com corner max
# Uso: ./scripts/gate_sim.sh [PLL_DIV]   (default: 1)
# =============================================================================
set -e

PLL_DIV=${1:-1}

NETLIST_RAW=syn/minisoc_top_syn.v
NETLIST=syn/minisoc_top_syn_nobb.v   # netlist sem os 2 blackboxes
SDF=syn/minisoc_top_syn.sdf
TB=tb/minisoc_top_e2e_tb.sv
STDCELL_V=/Tools/PDK/SAED32/EDK_Digital/lib/stdcell_rvt/verilog/saed32nm.v
MEM_BEHAV=rtl/minisoc_mem/minisoc_memory.sv
PLL_BEHAV=rtl/minisoc_pll/minisoc_pll_mock.sv
MEM_WRAPPER=wrappers/minisoc_memory_wrapper.sv

echo "=== Gate-level sim: PLL_DIV=$PLL_DIV ==="
echo "Netlist raw: $NETLIST_RAW"
echo "Netlist nobb: $NETLIST"
echo "SDF:         $SDF"
echo "StdCell:     $STDCELL_V"
echo "Mem behav:   $MEM_BEHAV"
echo "PLL behav:   $PLL_BEHAV"
echo "Mem wrapper: $MEM_WRAPPER"

# 0. Verificações de existência
for f in "$NETLIST_RAW" "$SDF" "$STDCELL_V" "$MEM_BEHAV" "$PLL_BEHAV" "$MEM_WRAPPER" "$TB"; do
    if [ ! -f "$f" ]; then
        echo "ERRO: $f não existe."
        exit 1
    fi
done

# 1. Remover os 2 blackboxes do netlist (W10-04)
echo "[1/5] Removendo blackboxes do netlist..."
sed -e '/^module minisoc_memory_ADDR_W10_DATA_W32_DEPTH1024/,/^endmodule/d' \
    -e '/^module minisoc_pll_mock/,/^endmodule/d' \
    "$NETLIST_RAW" > "$NETLIST"
echo "      $NETLIST gerado ($(wc -l < $NETLIST) linhas)"

# 2. Confirmar que os blackboxes sumiram
if grep -q "^module minisoc_memory_ADDR_W10_DATA_W32_DEPTH1024" "$NETLIST"; then
    echo "ERRO: minisoc_memory ainda no netlist"; exit 1
fi
if grep -q "^module minisoc_pll_mock" "$NETLIST"; then
    echo "ERRO: minisoc_pll_mock ainda no netlist"; exit 1
fi
echo "      blackboxes removidos OK"

# 3. Compilar stdcell + modelos comportamentais + wrapper + netlist + TB
echo "[2/5] Compilando..."
vlogan -full64 -sverilog -kdb -timescale=1ns/1ps \
    "$STDCELL_V" \
    "$MEM_BEHAV" \
    "$PLL_BEHAV" \
    "$MEM_WRAPPER" \
    "$NETLIST" \
    "$TB"

# 4. Elaborar com SDF
echo "[3/5] Elaborando com SDF..."
vcs -full64 -sverilog -timescale=1ns/1ps \
    -debug_access+all -kdb \
    -top minisoc_top_e2e_tb \
    -o simv_gate \
    -sdf max:minisoc_top_e2e_tb.u_dut:"$SDF" \
    "$STDCELL_V" "$MEM_BEHAV" "$PLL_BEHAV" "$MEM_WRAPPER" "$NETLIST" "$TB"

# 5. Rodar
echo "[4/5] Rodando..."
./simv_gate +PLL_DIV=$PLL_DIV 2>&1 | tee syn/gate_sim_div${PLL_DIV}.log

echo "[5/5] Resumo:"
grep -E "PASS|FAIL|RESULTADO|ALL PASS" syn/gate_sim_div${PLL_DIV}.log | tail -20
echo "=== Gate-level sim concluída ==="