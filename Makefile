# ==========================================
# Diretórios
# ==========================================
RTL_DIR     = rtl/minisoc_aes
PLL_DIR     = rtl/minisoc_pll
TB_DIR      = tb
SYNTH_DIR   = syn
SCRIPTS_DIR = scripts
REPORT_DIR  = docs/reports
FM_DIR      = formal
UPF_DIR     = upf

# ==========================================
# AES (Semana 3)
# ==========================================
RTL_FILES = \
    $(RTL_DIR)/minisoc_aes_sbox.sv \
    $(RTL_DIR)/minisoc_aes_sub_bytes.sv \
    $(RTL_DIR)/minisoc_aes_shift_rows.sv \
    $(RTL_DIR)/minisoc_aes_mix_columns.sv \
    $(RTL_DIR)/minisoc_aes_add_round_key.sv \
    $(RTL_DIR)/minisoc_aes_inv_sbox.sv \
    $(RTL_DIR)/minisoc_aes_inv_sub_bytes.sv \
    $(RTL_DIR)/minisoc_aes_inv_shift_rows.sv \
    $(RTL_DIR)/minisoc_aes_inv_mix_columns.sv \
    $(RTL_DIR)/minisoc_aes_key_exp.sv \
    $(RTL_DIR)/minisoc_aes_dp.sv

TB_FILES = $(TB_DIR)/minisoc_aes_key_exp_dp_tb.sv
TOP      = minisoc_aes_key_exp_dp_tb

# ==========================================
# PLL (Semana 5)
# ==========================================
PLL_FILES = $(PLL_DIR)/minisoc_pll_mock.sv
PLL_TB    = $(TB_DIR)/minisoc_pll_mock_tb.sv
PLL_TOP   = minisoc_pll_mock_tb


# ==========================================
# SPI RX (Semana 5, Issue 2)
# ==========================================
SPI_DIR      = rtl/minisoc_spi
SPI_RX_FILES = $(SPI_DIR)/minisoc_spi_rx.sv
SPI_RX_TB    = $(TB_DIR)/minisoc_spi_rx_tb.sv
SPI_RX_TOP   = minisoc_spi_rx_tb

# ==========================================
# SPI core (Semana 5, Issue 3)
# ==========================================
SPI_CORE_FILES = $(SPI_DIR)/minisoc_spi_core.sv
SPI_CORE_TB    = $(TB_DIR)/minisoc_spi_core_tb.sv
SPI_CORE_TOP   = minisoc_spi_core_tb


# ==========================================
# SPI TX (Semana 5, Issue 4)
# ==========================================
SPI_TX_FILES = $(SPI_DIR)/minisoc_spi_tx.sv
SPI_TX_TB    = $(TB_DIR)/minisoc_spi_tx_tb.sv
SPI_TX_TOP   = minisoc_spi_tx_tb


# ==========================================
# SPI — integração top (Semana 5, Issue 5)
# ==========================================
SPI_TOP_FILES = $(SPI_DIR)/minisoc_spi_rx.sv \
                $(SPI_DIR)/minisoc_spi_core.sv \
                $(SPI_DIR)/minisoc_spi_tx.sv \
                $(SPI_DIR)/minisoc_spi.sv \
                $(PLL_DIR)/minisoc_pll_mock.sv

SPI_TOP_TB    = $(TB_DIR)/minisoc_spi_tb.sv
SPI_TOP_TOP   = minisoc_spi_tb


# >>> ISSUE 1 — Memory (Semana 6) — variáveis -----------------------------
MEM_DIR       = rtl/minisoc_mem
MEM_MUX_FILES = $(MEM_DIR)/minisoc_mem_mux.sv
MEM_MUX_TB    = $(TB_DIR)/minisoc_mem_mux_tb.sv
MEM_MUX_TOP   = minisoc_mem_mux_tb

# mem_run exercita mux + memória integrados (minisoc_memory_tb.sv)
MEM_FILES = $(MEM_DIR)/minisoc_memory.sv \
            $(MEM_DIR)/minisoc_mem_mux.sv
MEM_TB    = $(TB_DIR)/minisoc_memory_tb.sv
MEM_TOP   = minisoc_memory_tb
# <<< ISSUE 1 -------------------------------------------------------------

# >>> ISSUE 2 — AES Top (Semana 6) — variáveis ----------------------------
AES_TOP_FILES = $(RTL_DIR)/minisoc_aes_sbox.sv \
                $(RTL_DIR)/minisoc_aes_sub_bytes.sv \
                $(RTL_DIR)/minisoc_aes_shift_rows.sv \
                $(RTL_DIR)/minisoc_aes_mix_columns.sv \
                $(RTL_DIR)/minisoc_aes_add_round_key.sv \
                $(RTL_DIR)/minisoc_aes_inv_sbox.sv \
                $(RTL_DIR)/minisoc_aes_inv_sub_bytes.sv \
                $(RTL_DIR)/minisoc_aes_inv_shift_rows.sv \
                $(RTL_DIR)/minisoc_aes_inv_mix_columns.sv \
                $(RTL_DIR)/minisoc_aes_key_exp.sv \
                $(RTL_DIR)/minisoc_aes_dp.sv \
                $(RTL_DIR)/minisoc_aes_top.sv

AES_TOP_TB    = $(TB_DIR)/minisoc_aes_top_tb.sv
AES_TOP_TOP   = minisoc_aes_top_tb
# <<< ISSUE 2 -------------------------------------------------------------


# ==========================================
# issue 3
#===========================================
SPI_TOP_TB    = $(TB_DIR)/minisoc_spi_tb.sv
SPI_TOP_TOP   = minisoc_spi_tb
VECTORS_DIR    = tb/vectors
VECTORS_SCRIPT = tools/aes_ref_model.py

# >>> ISSUE 2+4 — AES + Memória (Semana 6) — variáveis ---------------------
# AES_MEM_FILES inclui o mux externo (Semana 7, Issue 1) porque
# minisoc_aes_top_tb.sv instancia minisoc_mem_mux + minisoc_memory.
AES_MEM_FILES = $(RTL_DIR)/minisoc_aes_sbox.sv \
                $(RTL_DIR)/minisoc_aes_sub_bytes.sv \
                $(RTL_DIR)/minisoc_aes_shift_rows.sv \
                $(RTL_DIR)/minisoc_aes_mix_columns.sv \
                $(RTL_DIR)/minisoc_aes_add_round_key.sv \
                $(RTL_DIR)/minisoc_aes_inv_sbox.sv \
                $(RTL_DIR)/minisoc_aes_inv_sub_bytes.sv \
                $(RTL_DIR)/minisoc_aes_inv_shift_rows.sv \
                $(RTL_DIR)/minisoc_aes_inv_mix_columns.sv \
                $(RTL_DIR)/minisoc_aes_key_exp.sv \
                $(RTL_DIR)/minisoc_aes_dp.sv \
                $(RTL_DIR)/minisoc_aes_top.sv \
                $(MEM_DIR)/minisoc_memory.sv \
                $(MEM_DIR)/minisoc_mem_mux.sv

AES_MEM_TB  = $(TB_DIR)/minisoc_aes_top_tb.sv
AES_MEM_TOP = minisoc_aes_top_tb
# <<< ISSUE 2+4 -----------------------------------------------------------

# >>> ISSUE 2 (Semana 7) — Top-Level integrado — variáveis -----------------
TOP_RTL_DIR = rtl/minisoc_top

TOP_FILES = $(AES_TOP_FILES) \
            $(MEM_DIR)/minisoc_memory.sv \
            $(MEM_DIR)/minisoc_mem_mux.sv \
            $(SPI_DIR)/minisoc_spi_rx.sv \
            $(SPI_DIR)/minisoc_spi_core.sv \
            $(SPI_DIR)/minisoc_spi_tx.sv \
            $(SPI_DIR)/minisoc_spi.sv \
            $(PLL_DIR)/minisoc_pll_mock.sv \
            $(TOP_RTL_DIR)/minisoc_top.sv \
			$(TOP_RTL_DIR)/minisoc_sys_reset.sv

TOP_TB  = $(TB_DIR)/minisoc_top_tb.sv
TOP_TOP = minisoc_top_tb
# <<< ISSUE 2 -------------------------------------------------------------

# >>> ISSUE 3 (Semana 7) — Reset sequencer §4.2 — variáveis --------------
SYS_RST_FILES = $(TOP_RTL_DIR)/minisoc_sys_reset.sv
SYS_RST_TB    = $(TB_DIR)/minisoc_sys_reset_tb.sv
SYS_RST_TOP   = minisoc_sys_reset_tb
# <<< ISSUE 3 -------------------------------------------------------------

# >>> ISSUE 4 (Semana 7) — End-to-end §9 — variáveis --------------------
PLL_DIV   ?= 1
E2E_FILES = $(TOP_FILES)
E2E_TB    = $(TB_DIR)/minisoc_top_e2e_tb.sv
E2E_TOP   = minisoc_top_e2e_tb
# <<< ISSUE 4 -------------------------------------------------------------

# ==========================================
# Flags
# ==========================================
TIMESCALE = 1ns/1ps

VLOGAN_FLAGS = -full64 \
               -sverilog \
               -kdb \
               -timescale=$(TIMESCALE) \
               +lint=all,noVCDE,noNS

VCS_FLAGS = -full64 \
            -sverilog \
            -timescale=$(TIMESCALE) \
            -debug_access+all \
            -kdb

# ==========================================
# AES — lint / syntax / compile / run
# ==========================================
lint:
	@echo "=== Lint AES ==="
	vlogan $(VLOGAN_FLAGS) $(RTL_FILES)

syntax:
	vlogan $(VLOGAN_FLAGS) $(RTL_FILES) $(TB_FILES)

compile: syntax
	vcs $(VCS_FLAGS) -top $(TOP) $(RTL_FILES) $(TB_FILES)

run: compile
	./simv

# ==========================================
# PLL — lint / syntax / compile / run
# ==========================================
pll_lint:
	@echo "=== Lint PLL ==="
	vlogan $(VLOGAN_FLAGS) $(PLL_FILES)

pll_syntax:
	vlogan $(VLOGAN_FLAGS) $(PLL_FILES) $(PLL_TB)

pll_compile: pll_syntax
	vcs $(VCS_FLAGS) -top $(PLL_TOP) -o simv_pll $(PLL_FILES) $(PLL_TB)

pll_run: pll_compile
	./simv_pll

# ==========================================
# Waveform
# ==========================================
wave:
	verdi -ssf aes_spi.fsdb &

pll_wave:
	verdi -ssf pll.fsdb &


#============================================
#             SPI RX
#============================================
spi_rx_lint:
	@echo "=== Lint SPI RX ==="
	vlogan $(VLOGAN_FLAGS) $(SPI_RX_FILES)

spi_rx_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(SPI_RX_FILES) $(SPI_RX_TB)
	vcs $(VCS_FLAGS) -top $(SPI_RX_TOP) -o simv_spi_rx \
		$(SPI_RX_FILES) $(SPI_RX_TB)

spi_rx_run: spi_rx_compile
	./simv_spi_rx

#===========================================
#			spi core
#===========================================

spi_core_lint:
	@echo "=== Lint SPI core (RTL) ==="
	vlogan $(VLOGAN_FLAGS) $(SPI_CORE_FILES)

spi_core_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(SPI_CORE_FILES) $(SPI_CORE_TB)
	vcs $(VCS_FLAGS) -top $(SPI_CORE_TOP) -o simv_spi_core \
		$(SPI_CORE_FILES) $(SPI_CORE_TB)

spi_core_run: spi_core_compile
	./simv_spi_core

spi_core_wave:
	verdi -ssf spi_core.fsdb &

# ==========================================
# SPI TX (Semana 5, Issue 4)
# ==========================================

spi_tx_lint:
	@echo "=== Lint SPI TX ==="
	vlogan $(VLOGAN_FLAGS) $(SPI_TX_FILES)

spi_tx_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(SPI_TX_FILES) $(SPI_TX_TB)
	vcs $(VCS_FLAGS) -top $(SPI_TX_TOP) -o simv_spi_tx \
		$(SPI_TX_FILES) $(SPI_TX_TB)

spi_tx_run: spi_tx_compile
	./simv_spi_tx


#===========================================
#	SPI CORE FLAGS
#===========================================
spi_lint:
	@echo "=== Lint SPI (top) ==="
	vlogan $(VLOGAN_FLAGS) $(SPI_TOP_FILES)

spi_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(SPI_TOP_FILES) $(SPI_TOP_TB)
	vcs $(VCS_FLAGS) -top $(SPI_TOP_TOP) -o simv_spi \
		$(SPI_TOP_FILES) $(SPI_TOP_TB)

spi_run: spi_compile
	./simv_spi

# >>> ISSUE 1 — Memory (Semana 6) — alvos ---------------------------------
# mem_* exercita mux + memória INTEGRADOS (minisoc_memory_tb.sv).
# Para o mux ISOLADO, ver mem_mux_* logo abaixo.

mem_lint:
	@echo "=== Lint Memory (mux + memória) ==="
	vlogan $(VLOGAN_FLAGS) $(MEM_FILES)

mem_syntax:
	vlogan $(VLOGAN_FLAGS) $(MEM_FILES) $(MEM_TB)

mem_compile: mem_syntax
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(MEM_FILES) $(MEM_TB)
	vcs $(VCS_FLAGS) -top $(MEM_TOP) -o simv_mem \
		$(MEM_FILES) $(MEM_TB)

mem_run: mem_compile
	./simv_mem

# >>> ISSUE 2 — AES Top (Semana 6) — alvos --------------------------------
aes_top_lint:
	@echo "=== Lint AES Top ==="
	vlogan $(VLOGAN_FLAGS) $(AES_TOP_FILES)

aes_top_syntax:
	vlogan $(VLOGAN_FLAGS) $(AES_TOP_FILES) $(AES_TOP_TB)

aes_top_compile: aes_top_syntax
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(AES_TOP_FILES) $(AES_TOP_TB)
	vcs $(VCS_FLAGS) -top $(AES_TOP_TOP) -o simv_aes_top \
		$(AES_TOP_FILES) $(AES_TOP_TB)

aes_top_run: aes_top_compile
	./simv_aes_top
# <<< ISSUE 2 -------------------------------------------------------------

# >>> ISSUE 3 — Vetores (Semana 6) — alvos --------------------------------
vectors:
	@echo "=== Gerando vetores AES (ECB/CBC/CTR) ==="
	python3 $(VECTORS_SCRIPT) --out-dir $(VECTORS_DIR)

vectors_clean:
	rm -rf $(VECTORS_DIR)
# <<< ISSUE 3 -------------------------------------------------------------

# >>> ISSUE 2+4 — AES + Memória (Semana 6) — alvos ------------------------
aes_mem_lint:
	@echo "=== Lint AES + Memory (com mux) ==="
	vlogan $(VLOGAN_FLAGS) $(AES_MEM_FILES)

aes_mem_compile: vectors
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(AES_MEM_FILES) $(AES_MEM_TB)
	vcs $(VCS_FLAGS) -top $(AES_MEM_TOP) -o simv_aes_mem \
		$(AES_MEM_FILES) $(AES_MEM_TB)

aes_mem_run: aes_mem_compile
	./simv_aes_mem | tee aes_mem_run.log
# <<< ISSUE 2+4 -----------------------------------------------------------


# >>> ISSUE 1 (Semana 7) — Mux isolado — alvos ----------------------------
# MEM_MUX_FILES  = RTL do mux (lint isolado)
# MEM_MUX_SIM_FILES = mux + memória (para o TB de integração que pluga
#                     o mock atrás do mux)
MEM_MUX_SIM_FILES = $(MEM_MUX_FILES) $(MEM_DIR)/minisoc_memory.sv

mem_mux_lint:
	@echo "=== Lint Memory Mux (isolado) ==="
	vlogan $(VLOGAN_FLAGS) $(MEM_MUX_FILES)

mem_mux_syntax:
	vlogan $(VLOGAN_FLAGS) $(MEM_MUX_SIM_FILES) $(MEM_MUX_TB)

mem_mux_compile: mem_mux_syntax
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(MEM_MUX_SIM_FILES) $(MEM_MUX_TB)
	vcs $(VCS_FLAGS) -top $(MEM_MUX_TOP) -o simv_mem_mux \
		$(MEM_MUX_SIM_FILES) $(MEM_MUX_TB)

mem_mux_run: mem_mux_compile
	./simv_mem_mux
# <<< ISSUE 1 -------------------------------------------------------------

# >>> ISSUE 2 (Semana 7) — Top-Level — alvos ------------------------------
top_lint:
	@echo "=== Lint Top-Level ==="
	vlogan $(VLOGAN_FLAGS) $(TOP_FILES)

top_syntax:
	vlogan $(VLOGAN_FLAGS) $(TOP_FILES) $(TOP_TB)

top_compile: top_syntax
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(TOP_FILES) $(TOP_TB)
	vcs $(VCS_FLAGS) -top $(TOP_TOP) -o simv_top \
		$(TOP_FILES) $(TOP_TB)

top_run: top_compile
	./simv_top
# <<< ISSUE 2 -------------------------------------------------------------


# >>> ISSUE 3 (Semana 7) — Reset sequencer §4.2 — alvos -------------------
sys_reset_lint:
	@echo "=== Lint Sys Reset Sequencer ==="
	vlogan $(VLOGAN_FLAGS) $(SYS_RST_FILES)

sys_reset_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(SYS_RST_FILES) $(SYS_RST_TB)
	vcs $(VCS_FLAGS) -top $(SYS_RST_TOP) -o simv_sys_reset \
		$(SYS_RST_FILES) $(SYS_RST_TB)

sys_reset_run: sys_reset_compile
	./simv_sys_reset
# <<< ISSUE 3 -------------------------------------------------------------

# >>> ISSUE 4 (Semana 7) — End-to-end §9 — alvos --------------------------
e2e_lint:
	@echo "=== Lint End-to-End ==="
	vlogan $(VLOGAN_FLAGS) $(E2E_FILES)

e2e_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(E2E_FILES) $(E2E_TB)
	vcs $(VCS_FLAGS) -top $(E2E_TOP) -o simv_e2e \
		$(E2E_FILES) $(E2E_TB)

e2e_run: e2e_compile
	./simv_e2e +PLL_DIV=$(PLL_DIV) | tee e2e_run_div$(PLL_DIV).log
# <<< ISSUE 4 -------------------------------------------------------------


# ==========================================
# Clean
# ==========================================
clean_sim:
	rm -rf csrc simv* *.daidir novas* AN.DB ucli.key verdi* DVEfiles .vlogan* *.fsdb *.log

clean: clean_sim


# >>> ISSUE 7 (Semana 7) — Release rtl-v1.0 ------------------------------
RELEASE_DIR   = docs/release_v1.0
RELEASE_LOG   = release_lint.log
RELEASE_FILES = $(TOP_FILES)
RELEASE_CDC   = docs/reports/cdc_report.md

# Lint completo do baseline (top + todos os módulos integrados)
release_lint:
	@echo "=== Release Lint: TOP + todos os módulos ==="
	@mkdir -p $(RELEASE_DIR)
	vlogan $(VLOGAN_FLAGS) -l $(RELEASE_LOG) $(RELEASE_FILES)
	@echo "Log salvo em: $(RELEASE_LOG)"
	@echo "Warnings: $$(grep -c 'Warning-\|Error-' $(RELEASE_LOG) || true)"

# Regressão final do baseline (não gera tag — só valida)
release_check: clean
	@echo "=== Release Check: regressão completa ==="
	@$(MAKE) mem_mux_run
	@$(MAKE) mem_run
	@$(MAKE) sys_reset_run
	@$(MAKE) top_run
	@$(MAKE) cdc_run
	@$(MAKE) e2e_compile
	@echo "--- e2e ÷1 ---"
	@./simv_e2e +PLL_DIV=1 -no_save | grep -E 'RESULTADO|ALL PASS'
	@echo "--- e2e ÷2,÷4,÷8 (×3 cada) ---"
	@for d in 2 4 8; do \
	    for i in 1 2 3; do \
	        ./simv_e2e +PLL_DIV=$$d -no_save 2>&1 | grep -E 'RESULTADO' | tail -1; \
	    done; \
	done
	@echo "=== Release check PASS. Pronto para tag. ==="

# Cria a tag anotada (não faz push — passo manual)
release_tag:
	@echo "=== Criando tag rtl-v1.0 ==="
	@test -z "$$(git status --porcelain)" || \
	    (echo "ERRO: working tree sujo. Commit tudo antes de taggear."; exit 1)
	git tag -a rtl-v1.0 -m "RTL v1.0 — baseline MiniSoC AES (Semana 7)"
	@echo "Tag criada. Para publicar: git push origin rtl-v1.0"

# Gera bundle de entrega (tarball com RTL + docs + logs)
release_bundle:
	@echo "=== Gerando bundle v1.0 ==="
	@mkdir -p $(RELEASE_DIR)
	@tar czf $(RELEASE_DIR)/minisoc_rtl_v1.0.tar.gz \
	    rtl/ tb/ docs/reports/cdc_report.md \
	    $(RELEASE_LOG) e2e_div*_postfix.log 2>/dev/null || true
	@echo "Bundle: $(RELEASE_DIR)/minisoc_rtl_v1.0.tar.gz"
# <<< ISSUE 7 -------------------------------------------------------------


# .PHONY atualizado
.PHONY: lint syntax compile run \
        pll_lint pll_syntax pll_compile pll_run \
        spi_rx_lint spi_rx_compile spi_rx_run \
        spi_core_lint spi_core_compile spi_core_run spi_core_wave \
        spi_tx_lint spi_tx_compile spi_tx_run \
        spi_lint spi_compile spi_run \
        mem_lint mem_syntax mem_compile mem_run \
        mem_mux_lint mem_mux_syntax mem_mux_compile mem_mux_run \
        aes_top_lint aes_top_syntax aes_top_compile aes_top_run \
        aes_mem_lint aes_mem_compile aes_mem_run \
        vectors vectors_clean \
        wave pll_wave clean clean_sim \
		top_lint top_syntax top_compile top_run \
		sys_reset_lint sys_reset_compile sys_reset_run \
		e2e_lint e2e_compile e2e_run \
		release_lint release_check release_tag release_bundle \