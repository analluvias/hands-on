# Lint Triage — RTL v1.0 (Issue 7, Semana 7)

**Data**: 2026-12-03
**Comando**: `make release_lint`
**Log**: `release_lint.log` (51 linhas)
**Ferramenta**: VCS `vlogan +lint=all,noVCDE,noNS`

**Total de warnings**: 0
**Total de errors**: 0

---

## 1. Sumário por semana

| Semana | Módulos | Warnings | Errors |
|---|---|---|---|
| **S3** | AES primitives (11 arquivos) | 0 | 0 |
| **S5** | SPI (4 arquivos) + PLL mock | 0 | 0 |
| **S6** | AES top + Memory (2 arquivos) | 0 | 0 |
| **S7** | mem_mux + sys_reset + top (3 arquivos) | 0 | 0 |
| **Total** | **21 arquivos** | **0** | **0** |

**Veredito**: **PASS** — RTL v1.0 liberado para tag.

---

## 2. Sanity check executado

| Check | Comando | Resultado |
|---|---|---|
| Log tem conteúdo | `wc -l release_lint.log` | 51 linhas ✓ |
| Todos os 21 módulos parseados | `grep -c "Parsing design file" release_lint.log` | **21** ✓ |
| Flag `+lint=all` aplicada | `grep -c "+lint=all" release_lint.log` | **1** ✓ |
| Nenhum warning | `grep -ciE "warn" release_lint.log` | **0** ✓ |
| Nenhum error | `grep -cE "^Error-" release_lint.log` | **0** ✓ |
| Análise completa | `tail release_lint.log` | "CPU time: .391 seconds to compile" ✓ |

---

## 3. Metodologia

Flag `+lint=all,noVCDE,noNS` cobre:

- **IWU / WU**: signals unused
- **WSNTL**: signal not tested / not read
- **CDNC**: case default missing
- **LCA**: latch inferred
- **PCWM**: port connection width mismatch
- **MCD**: multi-driver
- **TFIPC**: task/function port mismatch
- **UNOPTFLAT**: combinational loop
- **ZERO_REPL**: zero replication

**`noVCDE`** e **`noNS`** são as únicas supressões ativas; nenhuma afeta warning crítico-funcional.

---

## 4. Notas sobre ausência de warnings

Duas construções frequentemente flaggadas em projetos similares **não** foram sinalizadas, com justificativa:

### 4.1 `version_dbg_unused` em `minisoc_top.sv`

Saída `version_dbg` do `minisoc_spi` conectada a net não lido. Vlogan não emitiu `IWU` porque o net tem driver válido (porta de output de instância). `IWU` clássico dispara para **nets sem driver** ou **inputs desconectados** — não é o caso.

### 4.2 `cmd_start` em `minisoc_top.sv`

Pulse mantido para compatibilidade com `spi_core_tb.sv` e `spi_tb.sv`; não consumido pelo AES (que usa `cmd_start_toggle`). Mesma razão: driver válido, sem leitor → vlogan trata como OK. Se versões futuras sinalizarem, a triagem será `OK` com justificativa "compat de TB" (não bloqueante).

---

## 5. Conclusão

- [x] **0 errors** — RTL compila limpo
- [x] **0 warnings** — nenhum sinal de bug estrutural ou funcional
- [x] **21 módulos analisados** pelo lint
- [x] **Flags confirmadas** (`+lint=all,noVCDE,noNS`)
- [x] **Log anexado** (`release_lint.log`)
- [x] **RTL v1.0 liberado para tag**

**Assinatura**: Ana Meira — 2026-12-03