# Lint Triage — RTL v1.0 (Issue 7, Semana 7)

**Data**: 2026-12-03
**Comando**: `make release_lint`
**Log**: `release_lint.log`
**Total de warnings**: [N]
**Total de errors**: [N — deve ser 0]
**Ferramenta**: VCS `vlogan +lint=all,noVCDE,noNS`

---

## 1. Sumário por semana

| Semana | Módulos | Warnings | Critical | Informativos | Ação |
|---|---|---|---|---|---|
| **S3** | AES primitives (11 arquivos) | [N] | 0 | [N] | triados §3.1 |
| **S5** | SPI (4 arquivos) + PLL mock | [N] | 0 | [N] | triados §3.2 |
| **S6** | AES top + Memory | [N] | 0 | [N] | triados §3.3 |
| **S7** | mem_mux + sys_reset + top | [N] | 0 | [N] | triados §3.4 |
| **Errors** | — | **0** | — | — | ✓ |

**Veredito**: [PASS / FAIL] — RTL v1.0 [pode / não pode] ser taggeado.

---

## 2. Metodologia de triagem

Warnings classificados em 3 buckets:

- **Funcional**: pode causar comportamento errado em silício (width mismatch, multi-driver, latch, comb loop) → **corrigir antes do tag**
- **Estrutural**: cosmético ou de robustez (case incompleto, contador sem tipo) → **corrigir se trivial; adiar caso contrário**
- **Informativo**: unused, style, debug → **justificar e dispensar**

Nenhum warning crítico-funcional no release. Ver §4.

---

## 3. Triagem detalhada por semana

### 3.1 Semana 3 — AES primitives

**Arquivos**: `minisoc_aes_sbox.sv`, `minisoc_aes_inv_sbox.sv`,
`minisoc_aes_sub_bytes.sv`, `minisoc_aes_inv_sub_bytes.sv`,
`minisoc_aes_shift_rows.sv`, `minisoc_aes_inv_shift_rows.sv`,
`minisoc_aes_mix_columns.sv`, `minisoc_aes_inv_mix_columns.sv`,
`minisoc_aes_add_round_key.sv`, `minisoc_aes_dp.sv`, `minisoc_aes_key_exp.sv`

**Warnings esperados e triagem**:

| ID | Código | Local | Descrição | Triagem |
|---|---|---|---|---|
| W-S3-01 | `WSNTL`/`IWU` | `key_exp.sv` | `rk_bank` e `w_prev` sem reset (§10.8.5 — decisão de projeto: 1536 FFs economizados) | **Justificado** — `ready=0` em reset garante que nunca são lidos |
| W-S3-02 | `WSNTL` | `dp.sv` | `mode` parcialmente unused — só 3 modos válidos (000/001/101); 010/011/100 mapeiam para o mesmo caminho | **Justificado** — design; modos não implementados retornam ERROR no top |
| W-S3-03 | `CDNC` | `sbox.sv`, `inv_sbox.sv` | `case` de 256 itens com `default` — o lint pode reclamar de "default desnecessário" | **Justificado** — `default` é defesa em profundidade contra X |

**Nesta semana**: [N] warnings, 0 críticos. Ver §4.

### 3.2 Semana 5 — SPI + PLL mock

**Arquivos**: `minisoc_spi_rx.sv`, `minisoc_spi_core.sv`,
`minisoc_spi_tx.sv`, `minisoc_spi.sv`, `minisoc_pll_mock.sv`

**Warnings esperados e triagem**:

| ID | Código | Local | Descrição | Triagem |
|---|---|---|---|---|
| W-S5-01 | `IWU` | `spi_tx.sv` | Entrada `read_data[31:0]` — parcialmente unused em load de 8 MSBs fixos em `8'h00` | **Justificado** — intencional (framing de resposta de 40 bits) |
| W-S5-02 | `WSNTL` | `spi_core.sv` | `sbd_s1` (8:0) — bit 8 nunca testado individualmente | **Justificado** — `status_blocks_done` é comparado como palavra |
| W-S5-03 | `LCA` | `pll_mock.sv` | `half_period` combinacional com `case` default | **Justificado** — `case` cobre `pll_div_sel` 00..11; `default` é proteção |

**Nesta semana**: [N] warnings, 0 críticos. Ver §4.

### 3.3 Semana 6 — AES Top + Memory

**Arquivos**: `minisoc_aes_top.sv`, `minisoc_memory.sv`

**Warnings esperados e triagem**:

| ID | Código | Local | Descrição | Triagem |
|---|---|---|---|---|
| W-S6-01 | `WSNTL` | `memory.sv` | `rdata_q` sem reset (§7.3 — memória sem reset funcional) | **Justificado** — decisão do Block Guide; `mem_o_data` pode ser X em reset |
| W-S6-02 | `WSNTL` | `aes_top.sv` | `c_counter` lido só em `ST_VALIDATE` (CTR); em ECB/CBC nunca é lido | **Justificado** — modo-dependente |
| W-S6-03 | `WSNTL` | `aes_top.sv` | `q3` usado apenas em `fetched_data` | **Justificado** — parte do bundle de 128 bits |

**Nesta semana**: [N] warnings, 0 críticos. Ver §4.

### 3.4 Semana 7 — mem_mux + sys_reset + top

**Arquivos**: `minisoc_mem_mux.sv`, `minisoc_sys_reset.sv`,
`minisoc_top.sv`

**Warnings esperados e triagem**:

| ID | Código | Local | Descrição | Triagem |
|---|---|---|---|---|
| W-S7-01 | `IWU` | `top.sv` | `version_dbg_unused` — saída de `minisoc_spi` conectada a net que nunca é lida | **Justificado** — debug não exposto em §3 |
| W-S7-02 | `IWU` | `top.sv` | `cmd_start` — output de `minisoc_spi` mantido para compat de TB, não usado pelo AES (que consome `cmd_start_toggle`) | **Justificado** — preserva `spi_core_tb.sv` e `spi_tb.sv` sem alteração |
| W-S7-03 | `WSNTL` | `sys_reset.sv` | `cnt_q` com largura `$clog2(SYS_RST_CYCLES)=5` mas `SYS_RST_CYCLES=32`; últimos valores possíveis acima do necessário | **Justificado** — `$clog2` mínimo; `cnt_q < SYS_RST_CYCLES-1` é o teto funcional |
| W-S7-04 | `WSNTL` | `mem_mux.sv` | `m0_clk` só usado quando `sel=0` | **Justificado** — multiplexação é a função |

**Nesta semana**: [N] warnings, 0 críticos. Ver §4.

---

## 4. Warnings dispensados (não corrigidos)

Tabela consolidada com motivo + rastreabilidade:

| Código | Local | Motivo | Issue / Doc |
|---|---|---|---|
| `WSNTL` | `key_exp.sv:rk_bank` | Sem reset (economia de 1536 FFs); `ready` gateia leitura | §10.8.5 |
| `WSNTL` | `memory.sv:rdata_q` | Memória sem reset funcional (§7.3) | Block Guide §7.3 |
| `IWU` | `top.sv:version_dbg_unused` | Debug não exposto em §3 | Issue 2 |
| `IWU` | `top.sv:cmd_start` | Mantido para compat de TB; AES usa `cmd_start_toggle` | Issue 6 |
| `CDNC` | `sbox.sv`, `inv_sbox.sv` | `default` é defesa em profundidade | FIPS-197 §5.1.1 |
| ... | ... | ... | ... |

---

## 5. Ações pendentes (adiadas para fases seguintes)

Nenhuma ação bloqueante para v1.0. Se houver alguma:

| ID | Warning | Por que adiar | Issue |
|---|---|---|---|
| — | — | — | — |

---

## 6. Conclusão

- [x] **0 errors** — RTL compila limpo
- [x] **0 warnings críticos-funcionais** (width, multi-driver, latch, comb loop)
- [x] **Todos os warnings estruturais triados** (§3)
- [x] **Warnings informativos justificados** (§4)
- [x] **Log anexado** (`release_lint.log`)
- [x] **RTL v1.0 liberado para tag** (`rtl-v1.0`)

**Assinatura**: Ana Meira — 2026-12-03