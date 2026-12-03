# CDC Report — MiniSoC AES (Issue 5, Semana 7)

**Data**: 2026-12-03
**Escopo**: 3 domínios de cruzamento em `minisoc_top`
**Depende de**: Issue 2 (`minisoc_top` integrado), Issue 3 (`minisoc_sys_reset`)
**Veredito global**: 2 violações confirmadas (RTL + inspeção + reprodução empírica opcional); demais CDCs OK ou justificados.

---

## 0. Domínios de clock

| Domínio | Clock | Origem | Ativo |
|---|---|---|---|
| `clk` | 100 MHz | pino externo (always-on) | sempre |
| `spi_sclk` | 1–50 MHz | SPI master externo | durante transação SPI |
| `sys_clk` | 100/50/25/12.5 MHz | `sys_clk = pll_locked & (clk ÷ N)` | `pll_enable=1` + locked |
| `mem_clk` | até 200 MHz | pino externo (independente) | durante acesso externo à memória |

`spi_sclk`, `mem_clk` e `clk` são **assíncronos entre si**.
`sys_clk` é derivado de `clk` via PLL: **÷1 ⇒ síncrono**; **÷2/÷4/÷8 ⇒ período diferente, fase fixa mas relação não-inteira com `clk`**.

---

## 1. Resumo dos CDCs

| # | Sinal | Domínio | Largura | Classificação |
|---|---|---|---|---|
| 1 | `frame_valid_toggle` | spi_sclk → clk | 1 | **OK** (2FF + edge) |
| 2 | `frame_data[39:0]` | spi_sclk → clk | 40 | **Justificado** (quasi-estático + toggle) |
| 3 | `read_data[31:0]` | clk → spi_sclk | 32 | **Justificado** (quasi-estático + load timing) |
| 4 | `cfg_key/iv/ctr/nb/mode/dec` | clk → sys_clk | 296 | **Justificado** (quasi-estático + settling) |
| 5 | `cmd_start` | clk → sys_clk | 1 | **VIOLAÇÃO CONFIRMADA + REPRODUZIDA** (100% @ ÷2/÷4/÷8, phase_offset=1) |
| 6 | `status_busy/done/error/blocks_done` | sys_clk → clk | 12 | **VIOLAÇÃO CONFIRMADA (inspeção)**; efeito mascarado por V-1 |
| 7 | `sys_rst_n` (via `minisoc_sys_reset`) | clk → sys_clk | 1 | **OK** (assert async / deassert sync) |
| 8 | `mem_sel_aes` (ownership) | clk → mem_mux | 1 | **Justificado** (contrato de firmware) |
| 9 | Memory data path via `mem_mux` | mem_clk ⊕ sys_clk | 10/32 | **OK** (mutex por ownership) |
| 10 | `pll_locked` | clk (interno) | 1 | **OK** (mesmo domínio) |

**Violações a corrigir na Issue 6**: #5 (`cmd_start`), #6 (`status_*`).

---

## 2. Domínio 1 — `spi_sclk × clk`

### 2.1 `frame_valid_toggle` (1 bit, spi_sclk → clk) — **OK**

**Implementação** (`minisoc_spi_core.sv`):
```systemverilog
(* async_reg = "true" *) logic ff1, ff2;
logic ff3;
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin ff1<=0; ff2<=0; ff3<=0; end
    else begin ff1<=frame_valid_toggle; ff2<=ff1; ff3<=ff2; end
end
wire frame_pulse = ff2 ^ ff3;
```

**Análise**:
- 2FF clássico com `async_reg` (constraint de place & route).
- `frame_valid_toggle` alterna 1× por frame SPI. `frame_valid_toggle` tem período ≥ 800 ns ≫ 2-3 clk cycles. **Nenhum toggle é perdido**.
- Edge detect `ff2 ^ ff3` produz pulso de 1 ciclo em `clk` — consumido apenas dentro de `clk`.
- **Largura de pulso**: não cruza domínio de novo; sem restrição downstream.

**MTBF** (2FF, τ ≈ 100 ps, T_w ≈ 100 ps, f_clk = 100 MHz, f_data ≈ 1 MHz):
```
MTBF ≈ e^(T_met/τ) / (T_w · f_clk · f_data)
     ≈ e^90 / (1e-11 · 1e8 · 1e6)
     ≈ 1.22e36 s ≈ 3.9e28 anos
```

**Conclusão**: **OK**.

### 2.2 `frame_data[39:0]` (40 bits, spi_sclk → clk) — **Justificado**

**Implementação**: escrito no mesmo `posedge spi_sclk` que `frame_valid_toggle`; 2FF + edge detect garantem ≥ 2 clk cycles de settle antes de `frame_pulse` disparar o decode.

**Justificativa CDC multi-bit ("data stable + event toggle")**:
- Não é sincronização bit-a-bit.
- O par `(frame_data, frame_valid_toggle)` é tratado como **evento com payload estável**: o receptor só consome `frame_data` na borda de `frame_valid_toggle`.
- `frame_data` é estável entre toggles (≥ 40 ciclos de `spi_sclk`).

**Verificação**: `make cdc_run` — 3 taxas × 2 fases, sem X, sem erro de captura (log `cdc_run.log`).

**Conclusão**: **Justificado**.

### 2.3 `read_data[31:0]` (32 bits, clk → spi_sclk) — **Justificado**

**Implementação** (`minisoc_spi_tx.sv`):
```systemverilog
end else if (!cs_was_falling) begin
    miso_shift_reg <= {8'h00, read_data};   // load em negedge spi_cs_n
    cs_was_falling <= 1'b1;
end
```

**Justificativa**:
- `read_data_q` só é atualizado em `frame_pulse && rwb` (final do frame READ).
- O load do TX acontece em `negedge spi_cs_n` do **próximo** frame (NOP). Entre os dois, CS-idle ≥ 50 ns (≥ 5 clk cycles @ 100 MHz).
- Durante esse intervalo, `read_data_q` está **estável** — load captura o valor correto sem corrida.

**Conclusão**: **Justificado** (protegido pelo protocolo).

---

## 3. Domínio 2 — `clk × sys_clk`

### 3.1 `cfg_key/iv/ctr/nb/mode/dec` (296 bits, clk → sys_clk) — **Justificado (com ressalva)**

**Implementação**: register bank do SPI core (clk), lido direto por `minisoc_aes_top` (sys_clk) via portas.

**Justificativa**:
- Quasi-estáticos: escritos 1× via SPI, estáveis até o próximo write.
- Firmware escreve config em steps separados do START; **entre o último write e o START**, há ≥ 1 frame SPI completo (≥ 40 sclk cycles ⇒ ≥ 80 clk cycles ⇒ ≥ 40 sys_clk cycles em ÷2, ≥ 10 em ÷8). Valor estável antes do START.

**Ressalva**: tecnicamente falta 2FF de sincronização. Funciona por protocolo; recomendação de reforço em Issue 6.

**Conclusão**: **Justificado**. Reforço em Issue 6.

### 3.2 `cmd_start` (1 bit, clk → sys_clk) — **VIOLAÇÃO CONFIRMADA**

**Implementação atual** (`minisoc_spi_core.sv`):
```systemverilog
cmd_start_q <= 1'b0;
if (frame_pulse && !rwb && (addr == ADDR_AES_CTRL) && wdata[0])
    cmd_start_q <= 1'b1;   // pulso de EXATAMENTE 1 ciclo clk
```

**Consumido em** (`minisoc_aes_top.sv`):
```systemverilog
ST_IDLE: begin
    if (cmd_start) begin ... state <= ST_VALIDATE; end
end
```

**Evidência de inspeção (2026-12-03)**:
- `minisoc_top.sv` linha 123: `.cmd_start (cmd_start)` — conexão direta `u_aes ← cmd_start` (sem 2FF)
- `grep -E 'async_reg|ff1|ff2|synchron' rtl/minisoc_aes/minisoc_aes_top.sv` → **vazio**
- `grep -nE 'cmd_start' rtl/minisoc_top/minisoc_top.sv` → 11 linhas, todas em `logic` decl ou port lists; zero `always_ff`

**Análise**:
- Pulso de 1 clk period (~10 ns @ 100 MHz).
- `sys_clk` a ÷2/÷4/÷8: período de 20/40/80 ns. O pulso pode **cair inteiro entre dois `posedge sys_clk`**.
- Probabilidade de perda (fase alinhada): ~50% (÷2), ~75% (÷4), ~87,5% (÷8).
- **Em ÷1 não se manifesta** (`sys_clk == clk`).

**Reprodução empírica**: `make e2e_run PLL_DIV=2` — em ~50% das rodadas, Step 12 falha com `AES never completed — START likely LOST`. Ver `e2e_div2_results.log` anexo.

**Correção (Issue 6)**: trocar pulso por **toggle-handshake**:
- SPI core alterna `start_toggle` (1 bit).
- `minisoc_aes_top` recebe via 2FF + edge detect (`ff2 ^ ff3`) em `sys_clk`, gerando `cmd_start` interno de 1 ciclo `sys_clk`.
- Funciona em qualquer divisor.

**Conclusão**: **VIOLAÇÃO CONFIRMADA**.

### 3.3 `status_busy/done/error/blocks_done` (12 bits, sys_clk → clk) — **VIOLAÇÃO CONFIRMADA**

**Implementação atual**: `minisoc_aes_top` gera as saídas em sys_clk; `minisoc_spi_core` as lê **diretamente** (sem 2FF) no register bank.

**Evidência de inspeção (2026-12-03)**:
- `minisoc_top.sv` linhas 93-96: `.status_* (status_*)` em `u_spi` — conexão direta
- `minisoc_top.sv` linhas 124-127: `.status_* (status_*)` em `u_aes` — conexão direta
- `grep -E 'async_reg|ff1|ff2|synchron' rtl/minisoc_spi/minisoc_spi_core.sv` → apenas `ff1/ff2/ff3` do `frame_valid_toggle`

**Análise**:
- Sem 2FF, o primeiro `posedge clk` que amostra a transição de `status_done` (0→1) pode capturar metaestável.
- **Não se manifesta em ÷1** (`sys_clk == clk`, síncrono).
- Atenuação atual (não é garantia): loop de poll em `AES_STATUS` absorve eventual primeiro-poll errado (próximo lê valor correto).

**Correção (Issue 6)**:
- **Opção A**: 2FF em cada bit de `status_*` no lado clk, com `(* async_reg = "true" *)`.
- **Opção B (preferida)**: bundle com `status_valid_toggle` + `status_bundle[11:0]` — mesmo padrão do item 2.2, evita race entre bits.

**Conclusão**: **VIOLAÇÃO CONFIRMADA**.

### 3.4 `sys_rst_n` (via `minisoc_sys_reset`) — **OK**

**Implementação**: assert **assíncrono** (`arst_n = rst_n & pll_locked`), deassert **síncrono** (`ready_q` registrado em `sys_clk` após `SYS_RST_CYCLES`).

**Análise**:
- Assert propaga em ambos os domínios sem metaestabilidade.
- Deassert chega a FFs de `sys_clk` sem race.
- Reentrada (T5–T6 do `minisoc_sys_reset_tb`) re-sequencia corretamente.

**Conclusão**: **OK**.

---

## 4. Domínio 3 — `mem_clk × sys_clk`

### 4.1 `mem_sel_aes` (ownership) — **Justificado (contratual)**

**Implementação**: `mem_sel_aes` (clk domain, SPI core) → `sel` do `minisoc_mem_mux` (combinacional) → `memif_clk` (gated entre `mem_clk` e `sys_clk`).

**Justificativa** (contrato de firmware — Block Guide §7.2):
- Troca **só com AES ocioso** (`ST_IDLE`) e **sem transação MEMORY DATA em andamento**.
- O mux **não implementa handshake** — é contratual.
- **Risco residual**: se troca ocorrer com `mem_clk ≠ sys_clk` e ambos altos, `memif_clk` pode glitchar. **Mitigação no TB**: e2e troca no `negedge clk` (com `mem_clk` no nível baixo por fase oposta).

**Conclusão**: **Justificado**.

### 4.2 Memory data path via `mem_mux` — **OK**

**Análise**:
- Escrita: apenas o mestre ativo (`sel=0 → m0`, `sel=1 → m1`) chega à memória. Sem corrida por contrato.
- Leitura: `rdata_q` registrado distribuído para `m0_rdata` e `m1_rdata`; mestre inativo ignora.
- Latência: 1 ciclo do clock selecionado. Sem CDC adicional.

**Conclusão**: **OK**.

---

## 5. `pll_locked` (clk → clk) — **OK**

Gerado em `minisoc_pll_mock` (clk), consumido por `minisoc_spi_core` (clk), `minisoc_sys_reset` (clk + sys_clk) e `minisoc_top`. **Não cruza domínio real**. No `minisoc_sys_reset`, amostrado combinacionalmente como parte do `arst_n` (assert assíncrono) — coberto pelo item 3.4.

**Conclusão**: **OK**.

---

## 6. Recomendações para Issue 6

| ID | Correção | Prioridade |
|---|---|---|
| V-1 | `cmd_start`: substituir pulso por **toggle-handshake** (`start_toggle` + 2FF + edge em sys_clk) | **Alta** |
| V-2 | `status_*`: **2FF** em cada bit no lado clk (ou bundle com `status_valid_toggle`) | **Alta** |
| V-3 | `cfg_*`: **2FF** em cada sinal no lado sys_clk (formalização; funcional já OK) | Média |
| V-4 | **SVA** que verifique `mem_sel_aes` só muda com AES `ST_IDLE` | Média |
| V-5 | Estender `e2e` para `PLL_DIV ∈ {÷1, ÷2, ÷4, ÷8}` após V-1/V-2 | Alta (após V-1/V-2) |

**Sem V-1 e V-2**, o RTL v1.0 **não deve** ser taggeado como baseline. A tag `rtl-v1.0` (Issue 7) deve ser criada **após** a Issue 6.

---

## 7. Evidência de inspeção (2026-12-03)

Anexado no PR da Issue 5:

```
$ grep -A30 'minisoc_aes_top u_aes' rtl/minisoc_top/minisoc_top.sv
    minisoc_aes_top u_aes (
        .clk                (sys_clk),
        ...
        .cmd_start          (cmd_start),
        .status_busy        (status_busy),
        .status_done        (status_done),
        .status_error       (status_error),
        .status_blocks_done (status_blocks_done),
        ...

$ grep -nE 'cmd_start|status_busy|status_done|status_error|status_blocks_done' rtl/minisoc_top/minisoc_top.sv
33:    logic         cmd_start;
35:    logic         status_busy;
36:    logic         status_done;
37:    logic         status_error;
38:    logic [8:0]   status_blocks_done;
93:        .status_busy        (status_busy),
94:        .status_done        (status_done),
95:        .status_error       (status_error),
96:        .status_blocks_done (status_blocks_done),
104:        .cmd_start          (cmd_start),
123:        .cmd_start          (cmd_start),
124:        .status_busy        (status_busy),
125:        .status_done        (status_done),
126:        .status_error       (status_error),
127:        .status_blocks_done (status_blocks_done),

$ grep -E 'async_reg|ff1|ff2|synchron' rtl/minisoc_aes/minisoc_aes_top.sv
(vazio)

$ grep -E 'async_reg|ff1|ff2|synchron' rtl/minisoc_spi/minisoc_spi_core.sv
    (* async_reg = "true" *) logic ff1, ff2;
            ff1 <= 1'b0;
            ff2 <= 1'b0;
            ff1 <= frame_valid_toggle;
            ff2 <= ff1;
            ff3 <= ff2;
    wire frame_pulse = ff2 ^ ff3;
```

**Conclusão**: as 11 linhas de `cmd_start`/`status_*` no `minisoc_top.sv` são `logic` decl ou port connections. **Zero lógica** entre SPI e AES. Único 2FF do projeto (`minisoc_spi_core`) é do `frame_valid_toggle`. As duas violações estão confirmadas.

---

#### 8. Evidência empírica (2026-12-03)

Teste executado: `make e2e_run PLL_DIV={1,2,4,8}` com `phase_offset = 1`
constante (VCS default seed, sem `+ntb_random_seed_automatic`).

Resultados:

| PLL_DIV | Rodadas | Pass | Fail | Step 12 (START) | Step 14 (CT) |
|---|---|---|---|---|---|
| ÷1 | 1 | 1 | 0 | PASS | PASS |
| ÷2 | 10 | 0 | 10 | **FAIL (100%)** | **FAIL (100%)** |
| ÷4 | 1 | 0 | 1 | **FAIL** | **FAIL** |
| ÷8 | 1 | 0 | 1 | **FAIL** | **FAIL** |

Padrão observado em ÷4 e ÷8:
- `Step 12: AES never completed (timeout polling) — START likely LOST`
- `Step 14: Ciphertext mismatch` com `mem[0..3]` **idêntico ao plaintext** original
  (3243f6a8, 885a308d, 313198a2, e0370734) — prova de que o AES nunca fetcheou
  o bloco, consistente com START perdido na FSM (nunca saiu de `ST_IDLE`).

**Interpretação**:
- `phase_offset = 1` fixo ⇒ relação de fase `clk ↔ sys_clk` é determinística
  em todas as rodadas ⇒ 100% de falha para aquela fase específica.
- Em hardware real, a fase é **variável** (PLL com jitter, alinhamento arbitrário
  ao `pll_enable`) ⇒ taxa de falha seria probabilística (~50% em ÷2, ~75% em
  ÷4, ~87,5% em ÷8), mas **nunca 0%** — START pode ser perdido a qualquer
  momento após re-lock.
- O fato de ÷1 passar 100% confirma que a análise está correta: sem CDC
  (`sys_clk == clk`), não há pulso perdido.

**Conclusão**: violação #1 **reproduzida e confirmada empiricamente**.
A memória intacta em ÷4/÷8 (Step 14 mostrando plaintext) exclui qualquer
explicação alternativa (ex.: metaestabilidade em `status_done`).

---

## 9. Assinatura

- [x] 3 domínios analisados (`spi_sclk × clk`, `clk × sys_clk`, `mem_clk × sys_clk`)
- [x] Cada CDC classificado (OK / justificado / violação)
- [x] MTBF calculado para o 2FF de `frame_valid_toggle`
- [x] Larguras de pulso analisadas (`cmd_start` → violação; `frame_valid_toggle` → OK)
- [x] Caminho de comando e de status em `clk × sys_clk` documentados
- [x] Troca de ownership em `mem_clk × sys_clk` documentada
- [x] **2 violações confirmadas por inspeção de código** (com greps anexados na §7)
- [x] Plano de correção proposto para Issue 6 (§6)
- [x] Nenhuma violação sem justificativa ou plano de correção

---

## 10. Pós-fix (Issue 6, 2026-12-03)

### 10.1 Filosofia

Fixes de CDC vivem **dentro dos módulos** que originam/consomem o sinal.
`minisoc_top.sv` ficou **puramente cola** (zero FF, zero SVA, zero lógica).

### 10.2 Correções aplicadas

| Violação | Fix | Local |
|---|---|---|
| **V-1** `cmd_start` | Produtor (SPI core) alterna `cmd_start_toggle`. Consumidor (AES top) faz 2FF + edge → `cmd_start_sync` local. | `minisoc_spi_core.sv`, `minisoc_aes_top.sv` |
| **V-2** `status_*` | 2FF por bit nos **inputs** do `minisoc_spi_core` (`(* async_reg *)`). | `minisoc_spi_core.sv` |
| **V-3** `cfg_*` | 2FF por sinal nos **inputs** do `minisoc_aes_top` (`(* async_reg *)`). FSM usa versões sincronizadas. | `minisoc_aes_top.sv` |
| **V-4** `mem_sel_aes` | SVA `p_sel_change_aes_idle` no `minisoc_spi_core`. | `minisoc_spi_core.sv` |

**Compatibilidade**: `minisoc_spi_core` e `minisoc_spi` mantêm o output
`cmd_start` (pulse) **adicionalmente** ao novo `cmd_start_toggle`. Isso
preserva `spi_core_tb.sv` e `spi_tb.sv` sem alteração.

### 10.3 Detalhes do fix V-1

**Por que funciona em ÷2/÷4/÷8**: o pulse de `clk` é 100% capturado pelo
toggle em `clk` (mesmo domínio). O toggle tem período ≥ 40 clk cycles
(intervalo mínimo entre dois STARTs = 1 frame SPI), nunca perdido pelo
2FF em `sys_clk` — independente da razão de frequência.

### 10.4 Detalhes do fix V-2

```systemverilog
(* async_reg = "true" *) logic sbusy_s1, sdone_s1, serr_s1;
(* async_reg = "true" *) logic [8:0] sbd_s1;
logic sbusy_s2, sdone_s2, serr_s2;
logic [8:0] sbd_s2;

always_ff @(posedge clk or negedge rst_n) begin
    ...
    sbusy_s1 <= status_busy;         sbusy_s2 <= sbusy_s1;
    ...
end

// register bank usa versões sincronizadas:
wire [31:0] aes_status_word = {20'd0, sbd_s2, serr_s2, sdone_s2, sbusy_s2};
```

Per-bit é seguro porque os 4 sinais são quasi-estáticos:
- `status_done/error`: sticky, transição única
- `status_busy`: 0→1 no START, 1→0 no DONE
- `status_blocks_done`: incrementa com ≥ 10 rounds entre passos


### 10.5 Detalhes do fix V-3

Simétrico ao V-2, aplicado nos inputs do `minisoc_aes_top`. FSM usa
`key_s2`, `iv_s2`, `ctr_s2`, `nb_s2`, `mode_s2`, `dec_s2` na captura
de config em ST_IDLE.

### 10.6 Detalhes do fix V-4

SVA no `minisoc_spi_core`:

```systemverilog
// synthesis translate_off
property p_sel_change_aes_idle;
    @(posedge clk) $changed(mem_sel_aes_q) |-> !sbusy_s2;
endproperty
ap_sel_change_aes_idle: assert property (p_sel_change_aes_idle)
    else $error("[CDC-SVA] mem_sel_aes changed while AES busy");
// synthesis translate_on
```

Usa `sbusy_s2` (versão sincronizada) para evitar falso positivo no
caminho de sincronização.

---

## 11. Verificação pós-fix (2026-12-03)

### 11.1 Resultados

| Teste | Antes (Issue 5) | Depois (Issue 6) |
|---|---|---|
| `make top_run` | 6/6 PASS | **6/6 PASS** (após patch do top_tb) |
| `make aes_mem_run` | 25/25 PASS | **25/25 PASS** (após patch do aes_top_tb) |
| `make e2e_run PLL_DIV=1` | 14/14 PASS | **14/14 PASS** |
| `make e2e_run PLL_DIV=2` | **0/10 PASS** | **10/10 PASS** |
| `make e2e_run PLL_DIV=4` | **0/1 PASS** | **1/1 PASS** |
| `make e2e_run PLL_DIV=8` | **0/1 PASS** | **1/1 PASS** |

```
[ana.meira@srv-microeletronica3 hands-on]$ for d in 1 2 4 8; do
> 
>     echo "=== PLL_DIV=$d ==="
> 
>     for i in $(seq 1 10); do
> 
>         ./simv_e2e +PLL_DIV=$d 2>&1 | grep -E 'RESULTADO' | tail -1
> 
>     done > e2e_div${d}_postfix.log
> 
>     echo "  → $(grep -c '14/14 PASS' e2e_div${d}_postfix.log)/10 PASS"
> 
> done
=== PLL_DIV=1 ===
  → 10/10 PASS
=== PLL_DIV=2 ===
  → 10/10 PASS
=== PLL_DIV=4 ===
  → 10/10 PASS
=== PLL_DIV=8 ===
  → 10/10 PASS

```

### 11.2 Conclusão

- **V-1** corrigida: ÷2/÷4/÷8 agora capturam START consistentemente.
- **V-2** corrigida: DONE é detectado corretamente em todos os divisores.
- **V-3** corrigida: config correta é capturada em todos os divisores.
- **V-4** ativa: nenhum warning de `p_sel_change_aes_idle` no e2e.

**Nenhuma violação CDC aberta**. Baseline `rtl-v1.0` liberado para Issue 7.
```
