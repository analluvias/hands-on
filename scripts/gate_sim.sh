#!/bin/bash
# =============================================================================
# W10-04: gate-level simulation com SDF (VCS)
# Uso: ./scripts/gate_sim.sh [PLL_DIV]   (default: 1)
# =============================================================================
set -e

PLL_DIV=${1:-1}

NETLIST=syn/minisoc_top_syn.v
SDF=syn/minisoc_top_syn.sdf
TB=tb/minisoc_top_e2e_tb.sv
STDCELL_V=/Tools/PDK/SAED32/EDK_Digital/lib/stdcell_rvt/verilog/saed32nm.v

echo "=== Gate-level sim: PLL_DIV=$PLL_DIV ==="
echo "Netlist: $NETLIST"
echo "SDF:     $SDF"
echo "StdCell: $STDCELL_V"

if [ ! -f "$NETLIST" ]; then
    echo "ERRO: $NETLIST não existe. Rode 'make synth' primeiro."
    exit 1
fi
if [ ! -f "$SDF" ]; then
    echo "ERRO: $SDF não existe. Adicione write_sdf ao synth.tcl e rode 'make synth'."
    exit 1
fi
if [ ! -f "$STDCELL_V" ]; then
    echo "ERRO: $STDCELL_V não existe. Verifique o caminho da biblioteca SAED32."
    exit 1
fi

# 1. Compilar stdcell + netlist + TB
vlogan -full64 -sverilog -kdb -timescale=1ns/1ps \
    "$STDCELL_V" \
    "$NETLIST" \
    "$TB"

# 2. Elaborar com SDF anotado no DUT (u_dut dentro do TB)
#    -sdf max:<tb>.<dut>:<sdf>  → corner de delay máximo
vcs -full64 -sverilog -timescale=1ns/1ps \
    -debug_access+all -kdb \
    -top minisoc_top_e2e_tb \
    -o simv_gate \
    -sdf max:minisoc_top_e2e_tb.u_dut:"$SDF" \
    "$STDCELL_V" "$NETLIST" "$TB"

# 3. Rodar
./simv_gate +PLL_DIV=$PLL_DIV 2>&1 | tee syn/gate_sim_div${PLL_DIV}.log