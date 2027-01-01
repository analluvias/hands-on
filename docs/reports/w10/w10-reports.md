## 2. Relatório W10 — seções a atualizar/adicionar

### 2.1 Tabela final de MCPs (honesto/otimista)

```markdown
## Tabela final de MCPs — W10 (23/24 honestos)

| # | Registrador | MCP | Status | Justificativa |
|---|---|---|---|---|
| 1 | `state_reg_reg` (datapath) | 8 | Honesto | ST_ROUNDS = 32 ciclos |
| 2 | `round_key_q` | 8 | Honesto | Real ≥ 11 ciclos |
| 3 | `c_key`..`c_use_inv` | 8 | Honesto | Capturados em ST_IDLE |
| 4 | SPI regs | 8 | Honesto | T_CS_IDLE ≥ 50 ns |
| 5 | SPI `pipe_*`, `cmd_start_toggle_q` | 8 | Honesto | 1× por frame SPI |
| 6 | `ctr_reg` | 16 | Honesto | 1× por bloco (~406 ciclos) |
| 7 | `chain_reg` | 10 | Honesto | Real ~14 ciclos (ST_WRITE_DRAIN) |
| 8 | `block_idx`, `blocks_done_q`, `done_q` | 8 | Honesto | 1× por bloco |
| 9 | `error_q`, `round_idx_q`, `write_cnt`, `round_cnt` | 8 | Honesto | — |
| 10 | `en_q*`, `q0..q3` | 8 | Honesto | 1× por fetch |
| 11 | `sys_reset/cnt_q`, `ready_q` | 8 | Honesto | 32 ciclos |
| 12 | `key_exp/rcon_reg`, `cnt_reg` | 8 | Honesto | 1× por round |
| 13 | `key_exp/sub_word_q` | 3 | Honesto | Real 3 ciclos |
| 14 | `key_exp/rk_bank_reg`, `w_prev_reg` | 3 | Honesto | Real 3 ciclos |
| 15 | `key_start_reg` | 2 | Honesto | Real 2 ciclos |
| 16 | `fetch_cnt` | 6 | Honesto | Real 8 ciclos |
| 17 | `sub_cnt` | 4 | Honesto | Real 4 ciclos |
| 18 | `is_last_q` | 4 | Honesto | Real ~14 ciclos |
| 19 | `key_exp/state_oh` (8 bits, one-hot) | 2 | Honesto | W10-03: per-bit + unique case |
| 20 | `drain_cnt` | 4 | Honesto | Dwell 10 ciclos |
| 21 | `sub_phase_q` | 3 | Honesto | Dwell 32–320 |
| 22 | `cfg_valid_q` | 2 | Honesto | Dwell real 2 ciclos |
| 23 | `state_oh` (FSM 12 bits, one-hot) | 4 | Honesto | W10-02c: per-bit + unique case |
| 24 | `blocks_remaining` | 4 | !! Aceito | Dwell 10; path ST_IDLE 1 ciclo. Gate-level ÷1 PASS. Mitigação W10-02d → 24/24 na W11 |

**MCPs honestos: 23/24 (96%).** O único otimista (`blocks_remaining` MCP 4) foi validado em gate-level ÷1 (14/14 PASS) — aceito como dívida residual documentada, com mitigação opcional na W11.
```

### 2.2 Throughput medido em ÷1 (vs. latência real pós-one-hot)

O one-hot **não mudou a latência** (só o timing). A latência por bloco continua **~406 ciclos** (W9 §4.2: ST_FETCH=40, ST_FETCH_PREP=32, ST_ROUNDS=320, ST_WRITE=4, ST_WRITE_DRAIN=10). O throughput em ÷1 (2 GHz) permanece **~79 MB/s** (128 bits / 203 ns). O gate-level confirmou a latência (AES DONE after 3 polls, idêntico ao RTL).

```markdown
## Throughput — W10 (inalterado vs. W9)

| Métrica | W9 | W10 | Δ |
|---|---|---|---|
| Ciclos/bloco | ~406 | ~406 | 0 |
| Latência 1 bloco @ 2 GHz | ~203 ns | ~203 ns | 0 |
| Throughput ÷1 (2 GHz) | ~79 MB/s | ~79 MB/s | 0 |
| Throughput ÷2 (1 GHz) | ~39 MB/s | ~39 MB/s | 0 |
| Throughput ÷4 (500 MHz) | ~20 MB/s | ~20 MB/s | 0 |
| Throughput ÷8 (250 MHz) | ~10 MB/s | ~10 MB/s | 0 |

**Nota:** o one-hot (W10-02/03) melhorou o **timing** (MCPs honestos, WNS +0.01 ns), mas **não** a latência/throughput. O FSM continua com ~406 ciclos/bloco (320 em ST_ROUNDS). O throughput é limitado pelo FSM, não pelo datapath — um AES-128 verdadeiramente pipelined teria ~10 ciclos/bloco (~40× mais rápido), mas a arquitetura didática atual troca throughput por simplicidade e timing.
```

### 2.3 Plano de longo prazo (§7.4, datapath pipelined) — mantido

```markdown
## Plano de longo prazo (W11+, opcional)

### W10-02d — Registrar `cmd_start_sync` (fecha 24/24 MCPs honestos)
- **Ação:** registrar `cmd_start_sync` em 1 FF (`cmd_start_sync_q`) e usar no `ST_IDLE`/`leave_idle`.
- **Ganho:** tira o XOR do CDC do path crítico; `blocks_remaining` MCP 4 passa a honesto (dwell real ≥ 2 ciclos).
- **Custo:** +1 FF, +1 ciclo de latência no `ST_IDLE → ST_VALIDATE_1` (aceitável).
- **Resultado:** **24/24 MCPs honestos**.

### Pipeline do datapath (10 estágios) — throughput ~40×
- **Ação:** pipelinar o datapath AES em 10 estágios (1 round/estágio); FSM passa a emitir 1 bloco a cada ~10 ciclos.
- **Ganho:** throughput ~40× (~3.2 GB/s em ÷1).
- **Custo:** +1,280 FFs (10 × 128 bits de estado intermediário); reescrita do FSM e do datapath.
- **Aplicação:** só se o requisito de throughput for relevante (Block Guide não especifica). **Mantido como opcional.**
```

### 2.4 Seção "Dívida técnica" — critério de aceite

```markdown
## Dívida técnica — W10 (critério de aceite)

**Status:** 23/24 MCPs honestos. **1 item aceito** (`blocks_remaining` MCP 4 em `ST_IDLE`), validado em gate-level ÷1 (14/14 PASS). Mitigação W10-02d (registrar `cmd_start_sync`) planejada para W11 → 24/24.

| Item | Status | Mitigação | Issue |
|---|---|---|---|
| `blocks_remaining` MCP 4 em `ST_IDLE` (1 ciclo real) | !! Aceito (gate-level PASS) | W10-02d (registrar `cmd_start_sync`) | W11 |
| Throughput ~79 MB/s (FSM 406 ciclos/bloco) | Documentado | Pipeline do datapath (opcional) | W11+ |
| `sub_action_q` (2 FFs) | Opcional | One-hot direto de `st_*` | W11+ |

**Nenhum item "otimista" pendente sem mitigação.** O único otimista residual tem mitigação documentada e issue aberta para W11.
```

---

## 4. Resumo

| Entregável | Ação | Status |
|---|---|---|
| `constraints.sdc` — cabeçalho | Atualizar 22/22 → 23/24 + item aceito | pronto acima |
| `constraints.sdc` — bloco `blocks_remaining` | Comentário "aceito após gate-level" | pronto acima |
| Relatório W10 — tabela MCPs | 23/24 + item aceito | pronto acima |
| Relatório W10 — throughput | Inalterado (~79 MB/s); one-hot não muda latência | pronto acima |
| Relatório W10 — plano longo prazo | W10-02d, pipeline datapath, sub_action_q | pronto acima |
| Relatório W10 — dívida técnica | 23/24; 1 aceito com mitigação + issue W11 | pronto acima |
| Issue W11-01 | Abrir para `blocks_remaining` MCP 4 | pronto acima |

**Critério de aceite da W10-06:** seção "Dívida técnica" do relatório W10 **sem itens "otimista" pendentes sem mitigação**; o único otimista residual (`blocks_remaining` MCP 4) tem **mitigação documentada (W10-02d)** e **issue aberta para W11** — atendido.

---

## 5. Comentário de fechamento da W10-06

```
W10-06: documentação final — MCPs, throughput, dívida técnica

- constraints.sdc: cabeçalho atualizado (23/24 honestos; 1 aceito
  após gate-level W10-04); bloco blocks_remaining com nota "aceito".
- Relatório W10:
  - Tabela final de MCPs: 23/24 honestos (96%); 1 aceito
    (blocks_remaining MCP 4, gate-level ÷1 PASS).
  - Throughput: inalterado vs. W9 (~79 MB/s em ÷1; ~406 ciclos/bloco).
    O one-hot melhorou timing, não latência.
  - Plano de longo prazo: W10-02d (cmd_start_sync → 24/24),
    pipeline do datapath (~40× throughput, opcional), sub_action_q
    (limpeza opcional).
  - Dívida técnica: 23/24; 1 aceito com mitigação W10-02d e issue
    W11-01 aberta. Nenhum item otimista pendente sem mitigação.

Critério de aceite: atendido — seção "Dívida técnica" sem itens
"otimista" pendentes sem mitigação; 1 item aceito com mitigação
documentada e issue W11 aberta.
```

---

## Status da W10 (completa)

| Issue | Status | Resultado |
|---|---|---|
| W10-01 (bumps MCP) | ok | WNS -0.05 → ≥ 0 |
| W10-02 (one-hot FSM) | ok | MCP 5 → 4 honesto; unique case |
| W10-03 (one-hot key_exp) | ok | MCP 3 → 2 honesto |
| W10-04 (gate-level) | ok | 14/14 PASS ÷1 com SDF |
| W10-05 (regressão) | ok | Tudo PASS; 23/24 MCPs honestos |
| W10-06 (documentação) | ok | Tabela MCPs, throughput, dívida, issue W11 |