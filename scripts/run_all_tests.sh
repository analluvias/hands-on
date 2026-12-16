#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh — regressão completa do MiniSoC AES (Semana 9)
# =============================================================================
set -u
LOG_DIR="docs/reports/w9"
mkdir -p "$LOG_DIR"

FAIL=0

run() {
    local label="$1"
    shift
    echo ""
    echo "==================== $label ===================="
    if "$@"; then
        echo "[OK]   $label"
    else
        echo "[FAIL] $label (exit=$?)"
        FAIL=$((FAIL+1))
    fi
}

# 1) Testes unitários
run "AES primitives (key_exp+dp)"  make run
run "PLL mock"                    make pll_run
run "SPI RX"                      make spi_rx_run
run "SPI core"                    make spi_core_run
run "SPI TX"                      make spi_tx_run
run "SPI top (RX+core+TX)"        make spi_run
run "Memory (single-port)"        make mem_run
run "Memory mux (ownership)"      make mem_mux_run
run "Sys reset sequencer"         make sys_reset_run
run "Top-level integração"        make top_run
run "CDC stress"                  make cdc_run

# 2) AES+memória (25 casos)
run "AES+mem (25 casos)"          make aes_top_run

# 3) End-to-end (14 passos §9) em todos os divisores
run "E2E ÷1"  make e2e_run PLL_DIV=1
run "E2E ÷2"  make e2e_run PLL_DIV=2
run "E2E ÷4"  make e2e_run PLL_DIV=4
run "E2E ÷8"  make e2e_run PLL_DIV=8

# 4) Regressão 3x cada divisor
run "E2E regress (3×4 divisores)" make e2e_regress

echo ""
echo "==================================================="
if [ "$FAIL" -eq 0 ]; then
    echo " TUDO OK — $FAIL falhas"
else
    echo " FALHAS: $FAIL target(s)"
fi
echo "==================================================="
exit "$FAIL"