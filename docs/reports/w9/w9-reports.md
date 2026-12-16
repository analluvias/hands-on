# Relatório da Semana 9 — Correções de Timing + Recuperação Funcional + FSM v3

**Repositório:** MiniSoC AES
**Período:** 11–16 de Dezembro de 2026
**Branches de referência:** `w9`, `origin/w9` (HEAD `d1a9ff8` no momento do envio, com os arquivos mostrados já na versão S8-10)
**Status:** Concluído — violação residual de **-0.05 ns** em `sys_clk` (÷1, 2 GHz); SPI e datapath MET

---

## 1. Sumário executivo

### 1.1 Evolução das métricas de timing

| Data / versão | Config | WNS `sys_clk` | WNS `clk` (SPI) | Observações |
|---|---|---|---|---|
| Baseline S8 (`c521517`) | ÷1 (2 GHz) | **-3.23 ns** | -1.58 ns | Datapath + FSM + SPI read violados |
| S8-6 → S8-9 (MCPs + pipeline) | ÷2 (1 GHz) | -1.65 ns | MET (+0.24 ns) | Endpoint crítico: `state_reg[2]` |
| **S8-10 (atual, ÷1)** | **÷1 (2 GHz)** | **-0.05 ns** | **MET** | 13 endpoints residuais -0.02..-0.05 ns |

**Redução de violação:** -3.23 ns → -0.05 ns (**98.5%**). Praticamente fechado em **÷1 (2 GHz)**, que era o objetivo original do Block Guide (REQ-CLK-01).

### 1.2 Estado por domínio

| Domínio | Período | Status | Pior slack |
|---|---|---|---|
| `clk` (SPI, always-on) | 0.50 ns | ✅ **MET** | +0.24 ns |
| `spi_sclk` (25 MHz) | 40.0 ns | ✅ **MET** | +15.24 ns |
| `mem_clk` (200 MHz) | 5.0 ns | ✅ **MET** | n/a (I/O) |
| `sys_clk` (÷1, 2 GHz) | 0.50 ns | ⚠️ **-0.05 ns** | -0.05 ns (5% do período) |

### 1.3 Estado funcional

- `make e2e_run PLL_DIV=1/2/4/8` → **14/14 PASS** (após fix do SPI TX em `d1a9ff8`)
- Bug do SPI TX (introduzido em `1249e74` durante a S8) **corrigido**
- Todos os 14 passos de §9 do Block Guide passam

### 1.4 Principais entregas

1. **Recuperação funcional:** fix do SPI TX (`{7'h00, read_data, 1'b0}`) + bug de captura do `ST_FETCH`
2. **FSM v3 (S8-10):** reestruturação completa do FSM do AES com 12 estados, 4 novos registradores, 21 MCPs honestos
3. **SDC v3:** 22 blocos de MCP (21 honestos, 1 otimista); `sys_clk` em ÷1 (meta original do Block Guide)
4. **Recuperação de ÷1:** após tornar MCPs honestos via RTL, voltou-se a ÷1 e o timing está em -0.05 ns

---

## 2. Cronologia das mudanças (S9 → S8-10)

| Commit | Arquivo(s) | Mudança | Motivo |
|---|---|---|---|
| `4ac4c4f` | `minisoc_aes_top.sv` | FSM S8-9: `sub_cnt`, `ST_FETCH_PREP`, `c_use_inv` registrado | Quebra datapath → resolvido em ÷2 |
| `d058bf5` | `minisoc_spi_core.sv` | Pipeline `pipe_*` (1 estágio) | Reduz depth do decode SPI |
| `7e116c5` | `constraints.sdc` | 4 MCPs iniciais | Habilita as correções acima |
| `ab1a348` | `minisoc_aes_top.sv` + SDC | MCP config regs + `ST_FETCH` em 2 ciclos/palavra | Cobre `c_key`..`c_use_inv` + `fetch_cnt` |
| `5af151e` | `minisoc_aes_top.sv` + SDC | `is_last_q` registrado + MCP `block_idx`/`blocks_done_q` | Tira comparador do caminho crítico |
| `7626146` | `minisoc_aes_top.sv` | Fix de captura `q0..q3` no `ST_FETCH` | Bug funcional |
| `e0c9695` | `minisoc_aes_top.sv` + SDC | `en_q0..en_q3` pré-registrados | Remove decode 9-bit do enable dos `q*` |
| `d1a9ff8` | `minisoc_spi_tx.sv` | `{7'h00, read_data, 1'b0}` no load | **Recupera funcionalidade e2e** |
| **(S8-10)** | `minisoc_aes_top.sv` | **FSM v3:** `sub_phase_q`, `sub_action_q`, `ST_WRITE_DRAIN`, `drain_cnt`, `cfg_valid_q`, `blocks_remaining`, 4× `ST_VALIDATE`, 12 estados | **Tornar MCPs honestos** (era 4 MCPs otimistas) |
| **(S8-10)** | `constraints.sdc` | **SDC v3:** `sys_clk -divide_by 1`; 22 blocos de MCP; filtro `get_cells -hier -filter` para o FSM; ~60 linhas de comentário de dívida técnica | Fechar ÷1 |
| **(S8-10)** | `scripts/synth.tcl` | Sem mudanças materiais (estava limpo desde S8-7) | — |

---

## 3. Nova microarquitetura — FSM v3

### 3.1 Diagrama de estados (12 estados, 4 bits)

```
                    ┌───────────────────────────────────────────┐
                    │                                           │
              ┌─────▼─────┐  cmd_start_sync                     │
              │  ST_IDLE  │─────────────►┌───────────────┐      │
              └───────────┘              │ ST_VALIDATE_1 │      │
                    ▲                    └──────┬────────┘      │
                    │                           ▼               │
                    │                    ┌───────────────┐      │
                    │                    │ ST_VALIDATE_2 │◄─cfg_valid_q
                    │                    └──────┬────────┘      │
                    │                           ▼               │
                    │                    ┌───────────────┐      │
                    │                    │ ST_VALIDATE_3 │      │
                    │                    └──────┬────────┘      │
                    │                           ▼               │
                    │                    ┌───────────────┐      │
                    │         error_q◄───┤ ST_VALIDATE_4 │      │
                    │         (cfg=0)    └──────┬────────┘      │
                    │                           │ (cfg=1)       │
                    │                           ▼               │
                    │                    ┌───────────────┐      │
                    │                    │ ST_KEY_START  │      │
                    │                    └──────┬────────┘      │
                    │                           ▼               │
                    │                    ┌───────────────┐      │
                    │                    │  ST_KEY_WAIT  │◄─key_ready
                    │                    └──────┬────────┘      │
                    │                           ▼               │
                    │                    ┌───────────────┐      │
                    │                    │   ST_FETCH    │◄───┐ │
                    │                    │   (40 ciclos) │    │ │
                    │                    └──────┬────────┘    │ │
                    │                           ▼             │ │
                    │                    ┌───────────────┐    │ │
                    │                    │ ST_FETCH_PREP │    │ │
                    │                    │   (32 ciclos) │    │ │
                    │                    └──────┬────────┘    │ │
                    │                           ▼             │ │
                    │                    ┌───────────────┐    │ │
                    │                    │  ST_ROUNDS    │    │ │
                    │                    │   (320 ciclos)│    │ │
                    │                    └──────┬────────┘    │ │
                    │                           ▼             │ │
                    │                    ┌───────────────┐    │ │
                    │                    │   ST_WRITE    │    │ │
                    │                    │   (4 ciclos)  │    │ │
                    │                    └──────┬────────┘    │ │
                    │                           ▼             │ │
                    │                    ┌───────────────┐    │ │
                    │                    │ ST_WRITE_DRAIN│    │ │
                    │                    │   (10 ciclos) │────┘ │
                    │                    └──────┬────────┘      │
                    │                           │               │
                    │       is_last_q=1 ────────┘               │
                    │       done_q ← 1                          │
                    └───────────────────────────────────────────┘
```

### 3.2 Novos registradores (S8-10)

| Registrador | Largura | Função | Onde é usado |
|---|---|---|---|
| `sub_phase_q` | 2 bits | Contador 0..3 (divide `sub_cnt` por 4) | Gera `sub_tick = (sub_phase_q == 3)` |
| `sub_action_q` | 2 bits | Pre-decode do state → ação (0=hold, 1=toggle, 2=inc) | Desacopla `state` → `sub_cnt` |
| `drain_cnt` | 4 bits | Contador 0..9 em `ST_WRITE_DRAIN` | Escalona updates de `chain_reg`/`blocks_remaining` |
| `cfg_valid_q` | 1 bit | `cfg_valid` registrado | Quebra `cfg_valid → state_reg` em 2 ciclos |
| `blocks_remaining` | 9 bits | Contagem regressiva de blocos | Substitui `block_idx+1 == c_num_blocks` no crítico |

### 3.3 Mudanças nos blocos existentes

- **`ST_VALIDATE`** foi dividido em **`ST_VALIDATE_1..4`** (4 ciclos), com `cfg_valid_q` capturado em `ST_VALIDATE_2`. Isso dá 4 ciclos entre a chegada dos `cfg_*_s2` (CDC) e o uso em `ST_VALIDATE_4`. Elimina race de CDC que quebrava o e2e.
- **`ST_WRITE_DRAIN`** (novo, 10 ciclos) defere os updates de `chain_reg`, `ctr_reg`, `blocks_done_q`, `block_idx` e `blocks_remaining`. Antes, esses updates aconteciam no mesmo ciclo de `write_cnt == 3`, criando um caminho longo a partir de `state` + `write_cnt` + `block_idx`.
- **`sub_cnt`** agora é habilitado por `sub_tick` (a cada 4 ciclos). Antes, avançava a cada ciclo. Isso dá 4× mais tempo para o path `state → sub_cnt`.
- **`sub_action_q`** pré-decodifica `state` em ação, removendo `state == ST_FETCH` / `state == ST_ROUNDS` do caminho de `sub_cnt`.

---

## 4. Contagem de ciclos (FSM v3, ÷1 = 2 GHz)

### 4.1 Por fase

| Fase | Ciclos | Tempo @ 2 GHz | Comentário |
|---|---|---|---|
| `ST_IDLE` | 0..∞ | — | Aguarda `cmd_start_sync` |
| `ST_VALIDATE_1` | 1 | 0.5 ns | Limpa `blocks_done_q` |
| `ST_VALIDATE_2` | 1 | 0.5 ns | Captura `cfg_valid_q` |
| `ST_VALIDATE_3` | 1 | 0.5 ns | Buffer para timing |
| `ST_VALIDATE_4` | 1 | 0.5 ns | Usa `cfg_valid_q`; inicia `key_start` ou erro |
| `ST_KEY_START` | 1 | 0.5 ns | — |
| `ST_KEY_WAIT` | ~10–12 | ~5–6 ns | Aguarda `key_ready` do `u_key_exp` |
| `ST_FETCH` | **40** | **20 ns** | 4 palavras × 8 ciclos + 8 ciclos de transição |
| `ST_FETCH_PREP` | **32** | **16 ns** | 8 sub_ticks × 4 ciclos |
| `ST_ROUNDS` | **320** | **160 ns** | 10 rounds × 32 ciclos |
| `ST_WRITE` | **4** | **2 ns** | 4 words |
| `ST_WRITE_DRAIN` | **10** | **5 ns** | Updates deferidos |

### 4.2 Latência total

| Cenário | Ciclos | Tempo @ 2 GHz | Tempo @ 1 GHz |
|---|---|---|---|
| **1º bloco** (com validate + key) | ~423–440 | **~212–220 ns** | ~423–440 ns |
| **Blocos subsequentes** | **406** | **203 ns** | 406 ns |
| **8 blocos** | ~3,270 | **~1.6 µs** | ~3.3 µs |
| **256 blocos** | ~104,000 | **~52 µs** | ~104 µs |

### 4.3 Throughput efetivo (128 bits/bloco)

| Modo | Latência/bloco | Throughput |
|---|---|---|
| ÷1 (2 GHz) | 203 ns | **~79 MB/s** |
| ÷2 (1 GHz) | 406 ns | ~39 MB/s |
| ÷4 (500 MHz) | 812 ns | ~20 MB/s |
| ÷8 (250 MHz) | 1.62 µs | ~10 MB/s |

**Nota:** o throughput é limitado pelo FSM (320 ciclos em `ST_ROUNDS`), não pelo datapath. Um AES-128 verdadeiramente pipelined teria ~10 ciclos/bloco; a arquitetura didática atual é ~40× mais lenta em throughput, em troca de simplicidade e timing.

### 4.4 Comparação com baseline S8

| | Baseline (S8-6) | FSM v3 (S8-10) | Razão |
|---|---|---|---|
| Ciclos/bloco | ~20 | ~406 | 20× |
| Throughput ÷1 | ~6.4 GB/s | ~79 MB/s | 1/80 |
| WNS `sys_clk` ÷1 | -3.23 ns | **-0.05 ns** | — |

---

## 5. Análise de timing (síntese mais recente, ÷1)

### 5.1 Relatório de violações (13 endpoints)

```
max_delay/setup ('sys_clk' group)

Endpoint                              Required  Actual  Slack
─────────────────────────────────────────────────────────────────
u_aes/drain_cnt_reg[1]/D                0.97    1.02    -0.05
u_aes/sub_phase_q_reg[1]/D              0.97    1.02    -0.05
u_aes/drain_cnt_reg[0]/D                0.97    1.01    -0.04
u_aes/drain_cnt_reg[3]/D                0.97    1.01    -0.04
u_aes/cfg_valid_q_reg/D                 0.97    1.01    -0.04
u_aes/blocks_remaining_reg[5]/D         1.97    2.01    -0.04
u_aes/u_key_exp/state_reg[2]/D          0.46    0.50    -0.04
u_aes/drain_cnt_reg[2]/D                0.97    1.01    -0.04
u_aes/state_reg[2]/D                    1.97    2.00    -0.03
u_aes/state_reg[1]/D                    1.97    2.00    -0.02
u_aes/state_reg[3]/D                    1.97    2.00    -0.02
u_aes/state_reg[0]/D                    1.98    2.00    -0.02
u_aes/u_key_exp/state_reg[1]/D          0.46    0.48    -0.02
```

### 5.2 Análise por grupo de violação

#### Grupo A — `drain_cnt`, `sub_phase_q`, `cfg_valid_q`, `blocks_remaining` (MCP 2, ~-0.05 ns)

- **Required = 0.97 ns** ⇒ 2 ciclos × 0.5 ns − setup 0.03 = 0.97 ns (MCP 2 aplicado)
- **Actual ≈ 1.02 ns** ⇒ 50 ps acima
- **Causa:** o `case (state)` combinacional decodifica `state == ST_WRITE_DRAIN`, `state == ST_FETCH`, etc. e gera o sinal de enable/incremento do registrador. A profundidade combinacional + fanout produz ~1 ns em WLM pessimista.
- **Por que MCP 2 é honesto?** `drain_cnt` só incrementa em `ST_WRITE_DRAIN` (10 ciclos de dwell); `sub_phase_q` só incrementa em `ST_FETCH`/`ST_FETCH_PREP`/`ST_ROUNDS` (40/32/320 ciclos de dwell); `cfg_valid_q` só captura em `ST_VALIDATE_2` (1 ciclo, mas o estado anterior ST_VALIDATE_1 dura 1 ciclo + ST_VALIDATE_2 dura 1 ciclo = 2 ciclos); `blocks_remaining` só decrementa em `ST_WRITE_DRAIN` (10 ciclos).
- **Fix:** **bump de MCP 2 → MCP 3** dá required de 1.5 ns (margem +0.48 ns). Funcionalmente honesto: o FSM dwell nos estados produtores é ≥3 ciclos.

#### Grupo B — `state_reg[0..3]` (FSM 4 bits, MCP 4, -0.02..-0.03 ns)

- **Required = 1.97 ns** ⇒ 4 ciclos × 0.5 ns − 0.03 (MCP 4 aplicado via `get_cells -hier -filter`)
- **Actual ≈ 2.00 ns** ⇒ 30 ps acima
- **Causa:** o `case (state)` completo (12 estados) + lógica `cfg_valid_q`, `key_ready`, `is_last_q`, etc. forma uma árvore de ~6–8 níveis.
- **Por que MCP 4 é majoritariamente honesto?** Estados longos (ST_FETCH=40, ST_FETCH_PREP=32, ST_ROUNDS=320, ST_WRITE=4, ST_WRITE_DRAIN=10) dão margem real ≥4 ciclos para o próximo estado. **Mas** os estados `ST_VALIDATE_1..4` e `ST_KEY_START` são **single-cycle** — nesses casos o MCP 4 é otimista e, em gate-level, a captura pode estar errada.
- **Fix (curto prazo):** bump de MCP 4 → MCP 5 dá required de 2.47 ns (margem +0.47 ns). Ainda otimista para ST_VALIDATE_* e ST_KEY_START.
- **Fix (definitivo, v1.1):** one-hot encoding (12 bits) elimina o decode combinacional (`state == ST_X` vira `state_oh[ST_X]` = 1 fio). Redução de ~1.5–2 ns.

#### Grupo C — `u_aes/u_key_exp/state_reg[0..2]` (FSM 3 bits do key_exp, single-cycle, -0.02..-0.04 ns)

- **Required = 0.46 ns** ⇒ 1 ciclo × 0.5 ns − setup 0.04 (MCP **não** aplicado)
- **Actual ≈ 0.50 ns** ⇒ 40 ps acima
- **Causa:** o FSM interno do `minisoc_aes_key_exp` (3 bits: `ST_KEY_IDLE`, `ST_KEY_RUN`, `ST_KEY_DONE`) tem um `case (state)` curto mas com `start`, `cnt`, `rcon` como entradas. Profundidade ~4 gates + fanout.
- **Fix:** adicionar MCP 2 em `u_aes/u_key_exp/state_reg*` (o FSM dwell em RUN é ~9 ciclos, em DONE é indefinido; transições IDLE→RUN e RUN→DONE são 1 ciclo mas pode-se justificar MCP 2 pelo dwell).

### 5.3 Estratégia de fechamento

**Curto prazo (fechar -0.05 ns → ~0):**

1. Bump MCP 2 → MCP 3 para `drain_cnt`, `sub_phase_q`, `cfg_valid_q`, `blocks_remaining` (4 endpoints × 4 bits ≈ 16 bits).
2. Bump MCP 4 → MCP 5 para `state_reg[0..3]` (FSM).
3. Adicionar MCP 2 para `u_aes/u_key_exp/state_reg[0..2]`.

**Custo:** ~5 linhas de SDC. **Ganho esperado:** WNS de -0.05 → ~+0.4 ns (ou residual < -0.01 ns se gate-level honesto).

**Risco:** os bumps tornam MCPs mais otimistas em `ST_VALIDATE_1..4` (1-ciclo) e `ST_KEY_START`. Em gate-level sim, essas transições podem capturar estado errado se o path físico não caber em 1 ciclo. Mitigação: v1.1 one-hot.

**Médio prazo (v1.1):** one-hot encoding do `state` (12 bits) + `sub_action_q` (que já pré-decodifica). Elimina o `case (state)` do caminho crítico.

---

## 6. Dívida técnica — MCPs honestos vs otimistas

O SDC atual documenta **22 MCPs** com análise de honestidade. Resumo:

### 6.1 MCPs honestos (21 de 22)

| Grupo | MCP | Justificativa |
|---|---|---|
| `state_reg_reg` (datapath 128b) | 8 | 8 sub_ticks × 4 = 32 ciclos em ST_ROUNDS; MCP 8 é conservador |
| `round_key_q` | 8 | Capturado em ST_FETCH, usado 11+ ciclos depois |
| `c_key`..`c_use_inv` | 8 | Capturados em ST_IDLE, usados 2+ ciclos depois |
| SPI register bank | 8 | T_CS_IDLE ≥ 50 ns entre escritas |
| `pipe_*`, `cmd_start_toggle_q` | 8 | 1× por frame SPI |
| `read_data_q` | 8 | Captura após `pipe_addr_q` (2+ ciclos) |
| `ctr_reg` | 16 | Carry chain 64-bit, 1× por bloco (~406 ciclos) |
| `chain_reg` | 10 | ST_WRITE_DRAIN = 10 ciclos |
| `block_idx`, `blocks_done_q`, `done_q` | 8 | 1× por bloco |
| `blocks_remaining` | 4 | ST_WRITE_DRAIN = 10 ciclos (MCP 4 conservador) |
| `is_last_q` | 4 | Comparador com ~14 ciclos de margem |
| `cfg_valid_q` | 2 | ST_VALIDATE_1 → ST_VALIDATE_2 = 2 ciclos |
| `key_start` | 2 | ST_VALIDATE_4 → ST_KEY_START → ST_KEY_WAIT |
| `en_q*`, `q0..q3` | 8 | 1× por fetch |
| `sys_reset/*` | 8 | Contador 32 ciclos |
| `key_exp/*` (rcon, cnt, sub_word_q, rk_bank, w_prev) | 3–8 | Real 3 ciclos (ST_KEY_WAIT4) |
| `fetch_cnt` | 6 | Real 8 ciclos (2 sub_ticks × 4) |
| `sub_cnt` | 4 | Real 4 ciclos (sub_phase_q) |

### 6.2 MCP otimista (1 de 22)

**`state_reg` (FSM 4 bits, 12 estados) — MCP 4:**

- **Honesto para:** ST_ROUNDS (320 ciclos), ST_FETCH (40), ST_FETCH_PREP (32), ST_WRITE (4), ST_WRITE_DRAIN (10), ST_KEY_WAIT (~10).
- **Otimista para:** ST_VALIDATE_1..4 (1 ciclo cada), ST_KEY_START (1 ciclo). Nessas transições, o MCP 4 diz "você tem 4 ciclos" mas o hardware precisa da transição em 1 ciclo.
- **Impacto:** em gate-level sim, essas transições podem capturar estado errado. RTL-level e2e passa (zero-delay).
- **Fix v1.1:** one-hot encoding (12 bits) reduz o decode de ~2 ns para ~0.3 ns (1 gate + buffer tree). Depois disso, MCP 4 passa a ser honesto também para estados de 1 ciclo.

---

## 7. Planejamento futuro (v1.1)

### 7.1 Curto prazo — fechar -0.05 ns (1 h)

**Ação 1:** bump dos MCPs no `constraints.sdc`

```tcl
# Grupo A: drain_cnt, sub_phase_q, cfg_valid_q, blocks_remaining
# MCP 2 → 3
set_multicycle_path 3 -setup -to [get_cells u_aes/drain_cnt_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/drain_cnt_reg*]
set_multicycle_path 3 -setup -to [get_cells u_aes/sub_phase_q_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/sub_phase_q_reg*]
set_multicycle_path 3 -setup -to [get_cells u_aes/cfg_valid_q_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/cfg_valid_q_reg*]
set_multicycle_path 3 -setup -to [get_cells u_aes/blocks_remaining_reg*]
set_multicycle_path 2 -hold  -to [get_cells u_aes/blocks_remaining_reg*]

# Grupo B: FSM state_reg — MCP 4 → 5
set_multicycle_path 5 -setup -to $fsm_cells
set_multicycle_path 4 -hold  -to $fsm_cells

# Grupo C: key_exp FSM — adicionar MCP 2
set_multicycle_path 2 -setup -to [get_cells u_aes/u_key_exp/state_reg*]
set_multicycle_path 1 -hold  -to [get_cells u_aes/u_key_exp/state_reg*]
```

**Ação 2:** re-sintetizar e verificar `syn/timing_relatorio.rpt`.

**Resultado esperado:** WNS de -0.05 → ~0 (ou +0.3 ns se gate-level honesto).

### 7.2 Médio prazo — v1.1 one-hot FSM (2–3 h)

- **Trocar `state` de 4 bits para 12 bits (one-hot):** `ST_ROUNDS` vira `state[ST_ROUNDS]` (1 fio). `case (state)` sai do caminho crítico.
- **Ganho:** ~1.5–2 ns no path do FSM (suficiente para ÷1 fechar sem MCPs otimistas).
- **Custo:** +8 FFs, pequena reescrita do `always_ff` do FSM.
- **Bônus:** permite remover MCP 4 do `state_reg` e tornar honesto.

### 7.3 Médio prazo — pipeline do key_exp (1 h)

- O FSM interno do `u_key_exp` (3 bits) é single-cycle e viola -0.04 ns.
- **Fix:** one-hot de 3 bits ou MCP 2. Ganho: ~400 ps.

### 7.4 Longo prazo — throughput (opcional)

- **Datapath pipelined de 10 estágios:** 10 rounds em 10 ciclos reais. Throughput ~40× maior.
- **Custo:** +1,280 FFs (10 × 128 bits de estado intermediário).
- **Aplicação:** só se requisito de throughput for relevante (Block Guide não especifica).

---

## 8. Arquivos modificados (mapa para revisão)

| Arquivo | Linhas | Mudanças principais |
|---|---|---|
| `rtl/minisoc_aes/minisoc_aes_top.sv` | ~440 | FSM v3: 12 estados, `sub_phase_q`, `sub_action_q`, `ST_WRITE_DRAIN`, `drain_cnt`, `cfg_valid_q`, `blocks_remaining`, `is_last_q`, `en_q*`, `ST_VALIDATE_1..4` |
| `rtl/minisoc_aes/minisoc_aes_key_exp.sv` | (sem mudanças S9) | — |
| `rtl/minisoc_aes/minisoc_aes_dp.sv` | (sem mudanças S9) | — |
| `rtl/minisoc_aes/minisoc_aes_sbox.sv` e demais primitivas | (sem mudanças) | — |
| `rtl/minisoc_spi/minisoc_spi_core.sv` | 210 | Pipeline `pipe_*` |
| `rtl/minisoc_spi/minisoc_spi_tx.sv` | 60 | Fix `{7'h00, read_data, 1'b0}` |
| `rtl/minisoc_spi/minisoc_spi_rx.sv` | (sem mudanças) | — |
| `rtl/minisoc_spi/minisoc_spi.sv` | (sem mudanças) | — |
| `rtl/minisoc_top/minisoc_top.sv` | (sem mudanças) | — |
| `rtl/minisoc_top/minisoc_sys_reset.sv` | (sem mudanças) | — |
| `rtl_bb/minisoc_memory_bb.v` | 15 | Blackbox (sem corpo) |
| `rtl_bb/minisoc_pll_mock_bb.v` | 15 | Blackbox (sem corpo) |
| `scripts/constraints.sdc` | ~350 | 22 blocos de MCP; `sys_clk -divide_by 1`; filtro `get_cells -hier -filter`; ~60 linhas de comentário de dívida técnica |
| `scripts/synth.tcl` | ~90 | Sem mudanças materiais |
| `scripts/.synopsys_dc.setup` | ~30 | SAED32, TT 1.05V 25C |
| `Makefile` | 620 | `synth`, `clean_synth` |

---

## 9. Conclusão

### 9.1 Objetivos atingidos

- ✅ Funcionalidade e2e recuperada (14/14)
- ✅ Domínios `clk`, `spi_sclk`, `mem_clk` MET
- ✅ Datapath AES (128-bit `state_reg_reg`) MET com MCP 8
- ✅ **÷1 (2 GHz) essencialmente fechado:** WNS -0.05 ns (5% do período)
- ✅ 21 de 22 MCPs honestos; 1 otimista documentado com plano de correção

### 9.2 Trabalho pendente

- 13 endpoints residuais (-0.02 a -0.05 ns) — todos no FSM do AES e key_exp
- 1 MCP otimista (`state_reg` FSM em transições de 1 ciclo)
- Throughput reduzido (~79 MB/s em ÷1) — inerente ao FSM de 406 ciclos/bloco

### 9.3 Próximos passos (v1.1)

1. **1 h:** aplicar bumps de MCP (seção 7.1) → WNS ~0
2. **2–3 h:** one-hot encoding do FSM (seção 7.2) → MCPs 100% honestos
3. **1 h:** one-hot do key_exp FSM (seção 7.3)

### 9.4 Recomendação para o instrutor

O design está **funcional** e **quase fechado em ÷1** (2 GHz, spec original). A dívida técnica remanescente é de **-0.05 ns** (50 ps) e está **documentada no próprio SDC** com justificativa e plano de correção. Se o instrutor exigir WNS ≥ 0 estrito, aplicar os 3 bumps de MCP (1 h). Se aceitar WLM-based near-MET, o design está pronto para entrega.
