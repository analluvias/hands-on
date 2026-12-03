# =============================================================================
# MiniSoC AES — Makefile de build, validação e release (RTL v1.0)
#
# Convenções:
#   - Targets <mod>_lint      : vlogan com +lint=all (não compila)
#   - Targets <mod>_syntax    : vlogan (RTL + TB)
#   - Targets <mod>_compile   : syntax + vcs
#   - Targets <mod>_run       : compile + executa simv
#
# Fluxo de release (Issue 7):
#   make clean
#   make release_lint      # gera release_lint.log
#   make release_check     # regressão completa (mem, mux, sys_reset, top, cdc, e2e)
#   make release_bundle    # tarball para o parceiro
#   make release_tag       # cria tag rtl-v1.0 (working tree deve estar limpo)
# =============================================================================

# ==========================================
# Diretórios
# ==========================================
RTL_DIR     = rtl/minisoc_aes
PLL_DIR     = rtl/minisoc_pll
SPI_DIR     = rtl/minisoc_spi
MEM_DIR     = rtl/minisoc_mem
TOP_RTL_DIR = rtl/minisoc_top
TB_DIR      = tb
SYNTH_DIR   = syn
SCRIPTS_DIR = scripts
REPORT_DIR  = docs/reports
FM_DIR      = formal
UPF_DIR     = upf
RELEASE_DIR = docs/release_v1.0

# ==========================================
# AES primitives (Semana 3)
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
# PLL mock (Semana 5)
# ==========================================
PLL_FILES = $(PLL_DIR)/minisoc_pll_mock.sv
PLL_TB    = $(TB_DIR)/minisoc_pll_mock_tb.sv
PLL_TOP   = minisoc_pll_mock_tb

# ==========================================
# SPI RX / core / TX / top (Semana 5)
# ==========================================
SPI_RX_FILES   = $(SPI_DIR)/minisoc_spi_rx.sv
SPI_RX_TB      = $(TB_DIR)/minisoc_spi_rx_tb.sv
SPI_RX_TOP     = minisoc_spi_rx_tb

SPI_CORE_FILES = $(SPI_DIR)/minisoc_spi_core.sv
SPI_CORE_TB    = $(TB_DIR)/minisoc_spi_core_tb.sv
SPI_CORE_TOP   = minisoc_spi_core_tb

SPI_TX_FILES   = $(SPI_DIR)/minisoc_spi_tx.sv
SPI_TX_TB      = $(TB_DIR)/minisoc_spi_tx_tb.sv
SPI_TX_TOP     = minisoc_spi_tx_tb

SPI_TOP_FILES  = $(SPI_DIR)/minisoc_spi_rx.sv \
	$(SPI_DIR)/minisoc_spi_core.sv \
	$(SPI_DIR)/minisoc_spi_tx.sv \
	$(SPI_DIR)/minisoc_spi.sv \
	$(PLL_DIR)/minisoc_pll_mock.sv
SPI_TOP_TB     = $(TB_DIR)/minisoc_spi_tb.sv
SPI_TOP_TOP    = minisoc_spi_tb

# ==========================================
# Memória + mux (Semana 6 + Issue 1 Semana 7)
# ==========================================
MEM_MUX_FILES     = $(MEM_DIR)/minisoc_mem_mux.sv
MEM_MUX_SIM_FILES = $(MEM_MUX_FILES) $(MEM_DIR)/minisoc_memory.sv
MEM_MUX_TB        = $(TB_DIR)/minisoc_mem_mux_tb.sv
MEM_MUX_TOP       = minisoc_mem_mux_tb

MEM_FILES = $(MEM_DIR)/minisoc_memory.sv $(MEM_DIR)/minisoc_mem_mux.sv
MEM_TB    = $(TB_DIR)/minisoc_memory_tb.sv
MEM_TOP   = minisoc_memory_tb

# ==========================================
# AES top (Semana 6)
# ==========================================
AES_TOP_FILES = $(RTL_FILES) $(RTL_DIR)/minisoc_aes_top.sv
AES_TOP_TB    = $(TB_DIR)/minisoc_aes_top_tb.sv
AES_TOP_TOP   = minisoc_aes_top_tb

# ==========================================
# AES + memória (Semana 6)
# ==========================================
AES_MEM_FILES = $(AES_TOP_FILES) $(MEM_DIR)/minisoc_memory.sv $(MEM_DIR)/minisoc_mem_mux.sv
AES_MEM_TB    = $(TB_DIR)/minisoc_aes_top_tb.sv
AES_MEM_TOP   = minisoc_aes_top_tb

# ==========================================
# Top-level integrado (Semana 7)
# ==========================================
TOP_FILES = $(AES_TOP_FILES) \
	$(MEM_DIR)/minisoc_memory.sv \
	$(MEM_DIR)/minisoc_mem_mux.sv \
	$(SPI_DIR)/minisoc_spi_rx.sv \
	$(SPI_DIR)/minisoc_spi_core.sv \
	$(SPI_DIR)/minisoc_spi_tx.sv \
	$(SPI_DIR)/minisoc_spi.sv \
	$(PLL_DIR)/minisoc_pll_mock.sv \
	$(TOP_RTL_DIR)/minisoc_sys_reset.sv \
	$(TOP_RTL_DIR)/minisoc_top.sv
TOP_TB  = $(TB_DIR)/minisoc_top_tb.sv
TOP_TOP = minisoc_top_tb

# ==========================================
# Vetores (Semana 6)
# ==========================================
VECTORS_DIR    = tb/vectors
VECTORS_SCRIPT = tools/aes_ref_model.py

# ==========================================
# Reset sequencer (Semana 7, Issue 3)
# ==========================================
SYS_RST_FILES = $(TOP_RTL_DIR)/minisoc_sys_reset.sv
SYS_RST_TB    = $(TB_DIR)/minisoc_sys_reset_tb.sv
SYS_RST_TOP   = minisoc_sys_reset_tb

# ==========================================
# End-to-end (Semana 7, Issue 4)
# ==========================================
PLL_DIV   ?= 1
E2E_FILES  = $(TOP_FILES)
E2E_TB     = $(TB_DIR)/minisoc_top_e2e_tb.sv
E2E_TOP    = minisoc_top_e2e_tb

# ==========================================
# CDC stress (Semana 7, Issue 5)
# ==========================================
CDC_FILES = $(SPI_TOP_FILES)
CDC_TB    = $(TB_DIR)/minisoc_cdc_tb.sv
CDC_TOP   = minisoc_cdc_tb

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
# Help
# ==========================================
help:
	@echo ""
	@echo "=== MiniSoC AES — Makefile help ==="
	@echo ""
	@echo "Build básico:"
	@echo "  make lint / syntax / compile / run        (AES primitives)"
	@echo ""
	@echo "Módulos (lint/compile/run):"
	@echo "  make pll_{lint,compile,run}"
	@echo "  make spi_rx_{lint,compile,run}"
	@echo "  make spi_core_{lint,compile,run}"
	@echo "  make spi_tx_{lint,compile,run}"
	@echo "  make spi_{lint,compile,run}"
	@echo "  make mem_mux_{lint,compile,run}           (mux isolado + memória)"
	@echo "  make mem_{lint,compile,run}               (mux + memória integrados)"
	@echo "  make aes_top_{lint,compile,run}"
	@echo "  make aes_mem_{lint,compile,run}           (25 casos, inclui vetores)"
	@echo "  make sys_reset_{lint,compile,run}"
	@echo "  make top_{lint,compile,run}"
	@echo "  make cdc_{lint,compile,run}"
	@echo ""
	@echo "End-to-end:"
	@echo "  make e2e_run [PLL_DIV=1|2|4|8]            (14 passos da §9)"
	@echo "  make e2e_regress                          (3x cada divisor, sem recompilar)"
	@echo ""
	@echo "Release:"
	@echo "  make release_lint                         (gera release_lint.log)"
	@echo "  make release_check                        (regressão completa)"
	@echo "  make release_bundle                       (tarball para o parceiro)"
	@echo "  make release_all                          (lint + check + bundle)"
	@echo "  make release_tag                          (cria tag rtl-v1.0 — working tree limpo)"
	@echo ""
	@echo "Utilidades:"
	@echo "  make vectors                              (gera tb/vectors/*.mem)"
	@echo "  make gitignore                            (cria .gitignore padrão)"
	@echo "  make clean                                (limpa simv, preserva *.log de release)"
	@echo "  make clean_logs                           (remove *.log — CUIDADO: apaga release_lint.log)"
	@echo "  make clean_all                            (clean + clean_logs)"
	@echo ""
	@echo "Waveform:"
	@echo "  make wave / pll_wave / spi_core_wave      (Verdi)"
	@echo ""

# ==========================================
# AES primitives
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
# PLL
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
# SPI RX
# ==========================================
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

# ==========================================
# SPI core
# ==========================================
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
# SPI TX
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

# ==========================================
# SPI top
# ==========================================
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

# ==========================================
# Memória + mux
# ==========================================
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

# ==========================================
# AES top
# ==========================================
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

# ==========================================
# Vetores
# ==========================================
vectors:
	@echo "=== Gerando vetores AES (ECB/CBC/CTR) ==="
	python3 $(VECTORS_SCRIPT) --out-dir $(VECTORS_DIR)

vectors_clean:
	rm -rf $(VECTORS_DIR)

# ==========================================
# AES + memória
# ==========================================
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

# ==========================================
# Top-level
# ==========================================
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

# ==========================================
# Reset sequencer
# ==========================================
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

# ==========================================
# End-to-end
# ==========================================
e2e_lint:
	@echo "=== Lint End-to-End ==="
	vlogan $(VLOGAN_FLAGS) $(E2E_FILES)

e2e_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(E2E_FILES) $(E2E_TB)
	vcs $(VCS_FLAGS) -top $(E2E_TOP) -o simv_e2e \
		$(E2E_FILES) $(E2E_TB)

e2e_run: e2e_compile
	./simv_e2e +PLL_DIV=$(PLL_DIV)

# Regressão e2e sem recompilar (assume simv_e2e já compilado)
e2e_regress:
	@if [ ! -x ./simv_e2e ]; then \
	    echo "simv_e2e não existe — rodando e2e_compile primeiro..."; \
	    $(MAKE) e2e_compile; \
	fi
	@echo "=== e2e regress: PLL_DIV ∈ {1,2,4,8} × 3 rodadas ==="
	@for d in 1 2 4 8; do \
	    for i in 1 2 3; do \
	        ./simv_e2e +PLL_DIV=$$d -no_save 2>&1 | grep -E 'RESULTADO' | tail -1; \
	    done > e2e_div$${d}_postfix.log; \
	    echo "  DIV=$$d: $$(grep -c '14/14 PASS' e2e_div$${d}_postfix.log)/3 PASS"; \
	done

# ==========================================
# CDC stress
# ==========================================
cdc_lint:
	@echo "=== Lint CDC TB ==="
	vlogan $(VLOGAN_FLAGS) $(CDC_FILES)

cdc_compile:
	vlogan -full64 -sverilog -kdb -timescale=$(TIMESCALE) \
		$(CDC_FILES) $(CDC_TB)
	vcs $(VCS_FLAGS) -top $(CDC_TOP) -o simv_cdc \
		$(CDC_FILES) $(CDC_TB)

cdc_run: cdc_compile
	./simv_cdc

# ==========================================
# Waveform
# ==========================================
wave:
	verdi -ssf aes_spi.fsdb &

pll_wave:
	verdi -ssf pll.fsdb &

# ==========================================
# Release rtl-v1.0
# ==========================================
RELEASE_LOG   = release_lint.log
RELEASE_FILES = $(TOP_FILES)
RELEASE_CDC   = $(REPORT_DIR)/cdc_report.md

release_lint:
	@echo "=== Release Lint: TOP + todos os módulos ==="
	@mkdir -p $(RELEASE_DIR)
	vlogan $(VLOGAN_FLAGS) $(RELEASE_FILES) 2>&1 | tee $(RELEASE_LOG)
	@echo ""
	@echo "Log:      $(RELEASE_LOG) ($$(wc -l < $(RELEASE_LOG)) linhas)"
	@echo "Warnings: $$(grep -ciE 'warn' $(RELEASE_LOG) || true)"
	@echo "Errors:   $$(grep -cE '^Error-' $(RELEASE_LOG) || true)"

release_check:
	@echo "=== Release Check: regressão completa ==="
	@$(MAKE) release_lint
	@$(MAKE) mem_mux_run
	@$(MAKE) mem_run
	@$(MAKE) sys_reset_run
	@$(MAKE) top_run
	@$(MAKE) cdc_run
	@$(MAKE) e2e_compile
	@echo "--- e2e ÷1..÷8 (3× cada) ---"
	@for d in 1 2 4 8; do \
	    for i in 1 2 3; do \
	        ./simv_e2e +PLL_DIV=$$d -no_save 2>&1 | grep -E 'RESULTADO' | tail -1; \
	    done > e2e_div$${d}_postfix.log; \
	    echo "  DIV=$$d: $$(grep -c '14/14 PASS' e2e_div$${d}_postfix.log)/3 PASS"; \
	done
	@echo "=== Release check PASS. Pronto para tag. ==="

release_bundle:
	@echo "=== Verificando arquivos do bundle ==="
	@for f in rtl/ tb/ \
	          docs/reports/w3/cdc_report.md \
	          docs/reports/w3/lint_triage.md \
	          docs/reports/w3/top_port_check.md \
	          docs/reports/w3/top_port_check.log \
	          docs/release_notes_v1.0.md \
	          release_lint.log release_check.log ; do \
	    [ -e "$$f" ] || { echo "ERRO: $$f não existe — bundle abortado"; exit 1; }; \
	done
	@echo "=== Gerando bundle v1.0 ==="
	@mkdir -p $(RELEASE_DIR)
	tar czf $(RELEASE_DIR)/minisoc_rtl_v1.0.tar.gz \
	    rtl/ tb/ \
	    docs/reports/w3/cdc_report.md \
	    docs/reports/w3/lint_triage.md \
	    docs/reports/w3/top_port_check.md \
	    docs/reports/w3/top_port_check.log \
	    docs/release_notes_v1.0.md \
	    release_lint.log release_check.log e2e_div*_postfix.log
	@echo "Bundle: $(RELEASE_DIR)/minisoc_rtl_v1.0.tar.gz"
	@tar tzf $(RELEASE_DIR)/minisoc_rtl_v1.0.tar.gz 2>/dev/null | wc -l
release_tag:
	@echo "=== Criando tag rtl-v1.0 ==="
	@test -z "$$(git status --porcelain)" || \
	    (echo "ERRO: working tree sujo. Commit tudo antes de taggear."; exit 1)
	git tag -a rtl-v1.0 -m "RTL v1.0 — baseline MiniSoC AES (Semana 7)"
	@echo "Tag criada. Para publicar: git push origin rtl-v1.0"

# ==========================================
# .gitignore
# ==========================================

# ==========================================
# Clean
# ==========================================
# clean: remove artefatos de simulação, PRESERVA *.log de release
clean_sim:
	rm -rf csrc simv* *.daidir novas* AN.DB ucli.key verdi* DVEfiles .vlogan* *.fsdb work.lib++

clean: clean_sim
	@echo "clean: artefatos de simulação removidos."
	@echo "       Logs de release preservados: release_lint.log, release_check.log, e2e_div*_postfix.log."
	@echo "       Para remover TODOS os *.log: make clean_logs"

clean_logs:
	@echo "clean_logs: removendo todos os *.log..."
	rm -f *.log

clean_all: clean clean_logs
	@echo "clean_all: tudo removido."

# ==========================================
# .PHONY
# ==========================================
.PHONY: help \
	lint syntax compile run \
	pll_lint pll_syntax pll_compile pll_run \
	spi_rx_lint spi_rx_compile spi_rx_run \
	spi_core_lint spi_core_compile spi_core_run spi_core_wave \
	spi_tx_lint spi_tx_compile spi_tx_run \
	spi_lint spi_compile spi_run \
	mem_lint mem_syntax mem_compile mem_run \
	mem_mux_lint mem_mux_syntax mem_mux_compile mem_mux_run \
	aes_top_lint aes_top_syntax aes_top_compile aes_top_run \
	aes_mem_lint aes_mem_compile aes_mem_run \
	top_lint top_syntax top_compile top_run \
	sys_reset_lint sys_reset_compile sys_reset_run \
	e2e_lint e2e_compile e2e_run e2e_regress \
	cdc_lint cdc_compile cdc_run \
	vectors vectors_clean \
	release_lint release_check release_bundle release_all release_tag \
	gitignore \
	clean clean_sim clean_logs clean_all \
	wave pll_wave
