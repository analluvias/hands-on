#!/bin/bash
# =============================================================================
# W10-05: regressão completa (RTL + gate-level)
# Uso: ./scripts/w10_regress.sh
# =============================================================================
set -e

LOG_DIR=syn/w10_regress
mkdir -p "$LOG_DIR"

echo "=== W10-05 regressão completa ===" | tee "$LOG_DIR/summary.log"
date | tee -a "$LOG_DIR/summary.log"

# 1. AES primitives (key_exp + dp)
echo "[1/10] make run (AES primitives)" | tee -a "$LOG_DIR/summary.log"
make run > "$LOG_DIR/run.log" 2>&1 && echo "  PASS" | tee -a "$LOG_DIR/summary.log" || echo "  FAIL" | tee -a "$LOG_DIR/summary.log"

# 2. e2e_run ÷1/2/4/8
for d in 1 2 4 8; do
    echo "[2/10] make e2e_run PLL_DIV=$d" | tee -a "$LOG_DIR/summary.log"
    make e2e_run PLL_DIV=$d > "$LOG_DIR/e2e_div${d}.log" 2>&1
    grep -E "RESULTADO|ALL PASS|FAIL" "$LOG_DIR/e2e_div${d}.log" | tail -3 | tee -a "$LOG_DIR/summary.log"
done

# 3. e2e_regress (3x cada divisor)
echo "[3/10] make e2e_regress" | tee -a "$LOG_DIR/summary.log"
make e2e_regress > "$LOG_DIR/e2e_regress.log" 2>&1
grep -E "DIV=|PASS" "$LOG_DIR/e2e_regress.log" | tee -a "$LOG_DIR/summary.log"

# 4. aes_top_run (25 casos)
echo "[4/10] make aes_top_run" | tee -a "$LOG_DIR/summary.log"
make aes_top_run > "$LOG_DIR/aes_top_run.log" 2>&1
grep -E "RESULTADO|PASS|FAIL" "$LOG_DIR/aes_top_run.log" | tail -5 | tee -a "$LOG_DIR/summary.log"

# 5. aes_mem_run (25 casos)
echo "[5/10] make aes_mem_run" | tee -a "$LOG_DIR/summary.log"
make aes_mem_run > "$LOG_DIR/aes_mem_run.log" 2>&1
grep -E "RESULTADO|PASS|FAIL" "$LOG_DIR/aes_mem_run.log" | tail -5 | tee -a "$LOG_DIR/summary.log"

# 6. top_run
echo "[6/10] make top_run" | tee -a "$LOG_DIR/summary.log"
make top_run > "$LOG_DIR/top_run.log" 2>&1
grep -E "ALL PASS|FAIL|RESULTADO" "$LOG_DIR/top_run.log" | tail -3 | tee -a "$LOG_DIR/summary.log"

# 7. SPI
for t in spi_rx_run spi_core_run spi_tx_run spi_run; do
    echo "[7/10] make $t" | tee -a "$LOG_DIR/summary.log"
    make $t > "$LOG_DIR/${t}.log" 2>&1 && echo "  PASS" | tee -a "$LOG_DIR/summary.log" || echo "  FAIL" | tee -a "$LOG_DIR/summary.log"
done

# 8. mem / mem_mux
for t in mem_run mem_mux_run; do
    echo "[8/10] make $t" | tee -a "$LOG_DIR/summary.log"
    make $t > "$LOG_DIR/${t}.log" 2>&1 && echo "  PASS" | tee -a "$LOG_DIR/summary.log" || echo "  FAIL" | tee -a "$LOG_DIR/summary.log"
done

# 9. sys_reset_run
echo "[9/10] make sys_reset_run" | tee -a "$LOG_DIR/summary.log"
make sys_reset_run > "$LOG_DIR/sys_reset_run.log" 2>&1 && echo "  PASS" | tee -a "$LOG_DIR/summary.log" || echo "  FAIL" | tee -a "$LOG_DIR/summary.log"

# 10. cdc_run
echo "[10/10] make cdc_run" | tee -a "$LOG_DIR/summary.log"
make cdc_run > "$LOG_DIR/cdc_run.log" 2>&1 && echo "  PASS" | tee -a "$LOG_DIR/summary.log" || echo "  FAIL" | tee -a "$LOG_DIR/summary.log"

echo "=== Regressão concluída. Logs em $LOG_DIR ===" | tee -a "$LOG_DIR/summary.log"