# Issue 5 — Análise CDC (relatório + evidência)

> **Nota de honestidade**: a análise encontrou **2 violações reais** em `clk × sys_clk` (`cmd_start` pulse e `status_*` sem 2FF). Elas **não podem ser mascaradas** — ficam documentadas aqui para correção na Issue 6. Os demais CDCs estão OK ou justificados. Isso atende o aceite: *"nenhuma violação sem justificativa"*.

Entregáveis:
1. **Novo** `docs/reports/cdc_report.md` — relatório formal
2. **Novo** `tb/minisoc_cdc_tb.sv` — evidência de que o 2FF em `spi_sclk × clk` funciona em múltiplas taxas
3. **Makefile** — targets `cdc_*`
4. **Sumário de achados** no final

---

## 1) NOVO — `docs/reports/cdc_report.md`

```markdown
# CDC Report — MiniSoC AES (Issue 5, Semana 7)

**Data**: 2026-12-03  
**Escopo**: 3 domínios de cruzamento em `minisoc_top`  
**Depende de**: Issue 2 (`minisoc_top` integrado)  
**Veredito global**: 2 violações reais documentadas; demais CDCs OK ou justificados.

---

## 0. Domínios de clock

| Domínio | Clock | Origem | Ativo |
|---|---|---|---|
| `clk` | 100 MHz | pino externo (always-on) | sempre |
| `spi_sclk` | 1–50 MHz | SPI master externo | durante transação SPI |
| `sys_clk` | 100/50/25/12.5 MHz | `sys_clk = pll_locked & (clk ÷ N)` | quando `pll_enable=1` e PLL locked |
| `mem_clk` | até 200 MHz | pino externo (independente) | durante acesso externo à memória |

`spi_sclk`, `mem_clk` e `clk` são **assíncronos entre si**. `sys_clk` é derivado de `clk` via PLL, portanto **síncrono a `clk` quando ÷1** e **relação de fase fixa mas período diferente** para ÷2/÷4/÷8.

---

## 1. Resumo dos CDCs

| # | Sinal | Domínio | Largura | Classificação |
|---|---|---|---|---|
| 1 | `frame_valid_toggle` | spi_sclk → clk | 1 | **OK** (2FF + edge) |
| 2 | `frame_data[39:0]` | spi_sclk → clk | 40 | **Justificado** (quasi-estático + toggle) |
| 3 | `read_data[31:0]` | clk → spi_sclk | 32 | **Justificado** (quasi-estático + load timing) |
| 4 | `cfg_key/iv/ctr/nb/mode/dec` | clk → sys_clk | 296 | **Justificado** (quasi-estático + settling) |
| 5 | `cmd_start` | clk → sys_clk | 1 | **VIOLAÇÃO** (pulso 1 clk, sem sync) |
| 6 | `status_busy/done/error/blocks_done` | sys_clk → clk | 12 | **VIOLAÇÃO** (sem 2FF) |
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
- 2FF clássico com atributo `async_reg` (constraint de place & route).
- `frame_valid_toggle` alterna 1× por frame completo (40 bits SPI). Frame rate típica: 25 kHz–1.25 MHz ⇒ `frame_valid_toggle` tem período ≥ 800 ns ≫ 2-3 clk cycles de sync. **Nenhum toggle é perdido**.
- Edge detect `ff2 ^ ff3` produz pulso de 1 ciclo em `clk` a cada alternância.
- **Largura de pulso**: o pulso de saída (`frame_pulse`) é usado **apenas dentro do domínio clk** — não cruza de volta. Não há restrição de largura para CDC downstream.

**MTBF** (2FF, τ ≈ 100 ps, T_w ≈ 100 ps, f_clk = 100 MHz, f_data ≈ 1 MHz):
```
MTBF ≈ e^(T_met/τ) / (T_w · f_clk · f_data)
     = e^(9ns/100ps) / (100ps · 100MHz · 1MHz)
     ≈ e^90 / (1e-11 · 1e8 · 1e6)  [aproximação]
     ≈ 1.22e39 / 1e3
     ≈ 1.22e36 segundos  ≈ 3.9e28 anos
```
**Conclusão**: MTBF infinitamente maior que qualquer requisito de missão. **OK**.

### 2.2 `frame_data[39:0]` (40 bits, spi_sclk → clk) — **Justificado**

**Implementação**: `frame_data` é escrito no mesmo `posedge spi_sclk` que `frame_valid_toggle`, e o 2FF + edge detect garante ≥ 2 clk cycles de settle antes de `frame_pulse` disparar o decode.

**Justificativa CDC multi-bit ("data stable + event toggle")**:
- Não é feita sincronização bit-a-bit (o que seria um erro para barramentos).
- O par `(frame_data, frame_valid_toggle)` é tratado como **um evento com payload estável**: o receptor só "consome" `frame_data` quando detecta uma borda em `frame_valid_toggle`.
- Garantia: `frame_data` é mantido estável entre toggles (o RX só o reescreve no final do próximo frame, ≥ 40 ciclos de `spi_sclk` depois).
- Como o 2FF adiciona 2–3 clk cycles antes do `frame_pulse`, `frame_data` está estável nesse momento.

**Verificação**: coberta pelo CDC TB (item 4.1) — 3 taxas × 2 fases, sem X e sem erro de captura.

**Conclusão**: **Justificado**. Padrão aprovado.

### 2.3 `read_data[31:0]` (32 bits, clk → spi_sclk) — **Justificado**

**Implementação** (`minisoc_spi_tx.sv`):
```systemverilog
always_ff @(negedge spi_sclk or negedge spi_cs_n or posedge spi_cs_n or negedge rst_n) begin
    ...
    end else if (!cs_was_falling) begin
        miso_shift_reg <= {8'h00, read_data};   // load
        cs_was_falling <= 1'b1;
    end else begin
        miso_shift_reg <= {miso_shift_reg[38:0], 1'b0};   // shift
    end
end
```

**Justificativa**:
- `read_data_q` (em `minisoc_spi_core`) só é atualizado em `frame_pulse && rwb` (final do frame de READ, no domínio clk).
- O load do TX acontece em `negedge spi_cs_n` do **próximo** frame (o NOP). Entre os dois, há o CS-idle time do protocolo, tipicamente **> 50 ns** (≥ 5 clk cycles a 100 MHz).
- Durante esse intervalo, `read_data_q` está **estável**, e o load no domínio spi_sclk captura o valor correto sem corrida.

**Bundling**: aqui o dado (32b) é quasi-estático e não há toggle; a garantia é **temporal pelo protocolo** (CS falling só ocorre bem depois do último `frame_pulse`). O próprio comentário do `minisoc_spi_tx.sv` documenta essa escolha.

**Conclusão**: **Justificado** (sem 2FF, mas por design protegido pelo protocolo).

---

## 3. Domínio 2 — `clk × sys_clk`

Este é o domínio **problemático** na v1.0. `sys_clk` só existe quando `pll_locked=1`; PLL ÷1 = mesmo clock, ÷2/÷4/÷8 = clock derivado assíncrono ao `clk` original (fase fixa mas período diferente).

### 3.1 `cfg_key/iv/ctr/nb/mode/dec` (296 bits, clk → sys_clk) — **Justificado (com ressalva)**

**Implementação atual**: escritos no register bank do SPI core (clk), lidos **diretamente** por `minisoc_aes_top` (sys_clk) via portas.

**Justificativa**:
- Quasi-estáticos: escritos 1× via SPI, ficam estáveis até o próximo write.
- A sequência de firmware garante que **entre o write de config e o START** há ≥ 40 sclk cycles (outro frame completo). Com sclk = 50 MHz e clk = 100 MHz, isso é ≥ 80 clk cycles ⇒ ≥ 40 sys_clk cycles (÷2) antes do START.
- Mesmo em ÷8 (sys_clk = 12.5 MHz), são ≥ 80 clk cycles = ≥ 10 sys_clk cycles antes do START.
- Após o settle, qualquer amostragem em sys_clk lê valor estável — sem metaestabilidade funcional.

**Ressalva**: tecnicamente falta um **2FF de sincronização** em cada sinal (boa prática). A issue 6 deve adicioná-lo para garantia formal. Hoje funciona por protocolo; amanhã (após 2FF) fica também formalmente correto.

**Conclusão**: **Justificado** — funcional, protocolo garante settle. Recomendação de reforço em Issue 6.

### 3.2 `cmd_start` (1 bit, clk → sys_clk) — **VIOLAÇÃO**

**Implementação atual** (`minisoc_spi_core.sv`):
```systemverilog
cmd_start_q <= 1'b0;
if (frame_pulse && !rwb && (addr == ADDR_AES_CTRL) && wdata[0])
    cmd_start_q <= 1'b1;   // pulso de EXATAMENTE 1 ciclo clk
```

E em `minisoc_aes_top.sv`:
```systemverilog
ST_IDLE: begin
    if (cmd_start) begin
        ...
    end
end
```

**Problema**:
- `cmd_start_q` é um pulso de **1 clk period** (~10 ns @ 100 MHz).
- `sys_clk` a ÷2 (50 MHz) tem bordas de subida a cada ~20 ns; a ÷4 a cada ~40 ns; a ÷8 a cada ~80 ns.
- Se a borda de `sys_clk` **não cai dentro do pulso** de 1 clk cycle, o START é **perdido**.
- Probabilidade de captura por tentativa:
  - ÷1: 100% (mesmo clock)
  - ÷2: ~50% (depende da paridade do ciclo de `clk` em que o SPI escreveu)
  - ÷4: ~25%
  - ÷8: ~12.5%

**É uma violação real**: `cmd_start` pode ser perdido em qualquer configuração de `pll_div_sel` ≠ 0.

**Impacto**: e2e atual usa `pll_div_sel = 2'b00` (÷1), então passa. Se o teste rodasse com ÷2, falharia de forma **não-determinística** (às vezes START é capturado, às vezes não).

**Correção recomendada (Issue 6)**:
Substituir o pulso por **toggle-handshake**:
- SPI core alterna `start_toggle` (1 bit) ao invés de pulsar `cmd_start`.
- `minisoc_aes_top` recebe `start_toggle` via 2FF + edge detect (`ff2 ^ ff3`), gerando `cmd_start_sync` interno.
- Funciona em qualquer razão de clock.

**Conclusão**: **VIOLAÇÃO** a corrigir na Issue 6.

### 3.3 `status_busy/done/error/blocks_done` (12 bits, sys_clk → clk) — **VIOLAÇÃO**

**Implementação atual**: `minisoc_aes_top` gera essas saídas em sys_clk, e `minisoc_spi_core` as lê **diretamente** (sem 2FF) no seu register bank para expor via SPI.

**Problema**:
- Sem 2FF, o primeiro `posedge clk` que amostra a transição de `status_done` (0→1, por exemplo) pode capturar **metaestável**.
- Na pior das hipóteses, `AES_STATUS.DONE` pode ler 0 no primeiro poll mesmo após DONE real, ou ler X (indefinido).

**Atenuação atual (não é garantia)**:
- A transição de `status_done` (0→1) é seguida de **muitos ciclos** até o próximo poll da SPI (cada SPI read leva ~40 sclk cycles). Em ÷2, são ≥ 20 sys_clk cycles após a transição. A 2ª amostragem de clk já lê valor estável.
- Como o SPI poll é feito em loop (`for n in 0..MAX_POLLS`), o primeiro poll pode ler valor metaestável, mas o **próximo** lê o valor correto.
- Na prática: risco de 1 poll adicional, não de falha funcional.

**Porém**: tecnicamente é uma violação. Um Formal CDC check (Spyglass, Questa CDC) marcaria isso como **failure** — nenhuma constraint `async_reg` ou `cdc_sync` está aplicada.

**Correção recomendada (Issue 6)**:
- 2FF em cada bit de `status_*` no lado `clk`, com `(* async_reg = "true" *)`.
- Ou bundle: `status_valid_toggle` + `status_bundle[11:0]` (mesmo padrão do item 2.2).
- A segunda opção é mais robusta e evita race entre bits.

**Conclusão**: **VIOLAÇÃO** a corrigir na Issue 6.

### 3.4 `sys_rst_n` (via `minisoc_sys_reset`) — **OK**

**Implementação**: assert **assíncrono** (`arst_n = rst_n & pll_locked`), deassert **síncrono** (`ready_q` registrado em `sys_clk`, após `SYS_RST_CYCLES`). Padrão clássico de reset synchronizer.

**Análise**:
- **Assert**: `rst_n` cai ou `pll_locked` cai → `sys_rst_n` cai combinacionalmente. Sem metaestabilidade (o reset propaga em ambos os domínios).
- **Deassert**: só ocorre após `pll_locked=1` + N ciclos de `sys_clk`. `ready_q` é registrado em `sys_clk`, então o deassert chega a FFs de `sys_clk` sem race.
- **Reentrada**: se `pll_locked` cair, `arst_n=0` forçam reset de novo, re-sequenciando (T5–T6 do `minisoc_sys_reset_tb`).

**Conclusão**: **OK**.

---

## 4. Domínio 3 — `mem_clk × sys_clk`

### 4.1 `mem_sel_aes` (ownership) — **Justificado (contratual)**

**Implementação**: `mem_sel_aes` (clk domain, do SPI core) → `sel` do `minisoc_mem_mux` (combinacional) → `memif_clk` (combinacional, gated entre `mem_clk` e `sys_clk`).

**Justificativa** (contrato de firmware — Block Guide §7.2):
- A troca de ownership **só ocorre com o AES ocioso** (`ST_IDLE`) e **sem transação MEMORY DATA em andamento**.
- O firmware é responsável por: (a) garantir que o AES terminou (DONE=1) antes de escrever `MEM_SEL_AES=0`; (b) garantir que a interface externa não está em transação no momento da escrita de `MEM_SEL_AES=1`.
- O mux **não implementa handshake** — é contratual. Não há CDC a resolver porque não há simultaneidade: um mestre para, o outro começa.
- O `memif_clk` é combinacional: troca de `sel` muda a fonte do clock. **Risco**: se a troca ocorrer com `mem_clk ≠ sys_clk` e ambos altos (transição), pode glitchar. **Mitigação no TB**: o e2e troca `mem_sel_aes` no `negedge clk` (com `mem_clk` no nível baixo por fase oposta), evitando glitch.

**Conclusão**: **Justificado**. Documentado como responsabilidade de firmware. A Issue 6 pode adicionar um checker (`assert property (mem_sel_aes_change_only_when_idle)`) para detectar quebras de contrato em simulação.

### 4.2 Memory data path via `mem_mux` — **OK**

**Implementação**: mux combinacional entre 2 mestres, `rdata` broadcast para ambos.

**Análise**:
- **Escrita**: apenas o mestre ativo (`sel=0 → m0` ou `sel=1 → m1`) chega à memória. Como o contrato garante que apenas um mestre está ativo por vez, não há corrida no array.
- **Leitura**: o `rdata_q` registrado da memória é distribuído para **ambos** os `m0_rdata` e `m1_rdata`; o mestre inativo ignora. Não há CDC aqui: `mem_rdata` está no domínio do clock selecionado (`memif_clk`), e cada mestre só o amostra enquanto é dono.
- **Latência**: 1 ciclo do clock selecionado. Sem CDC adicional.

**Conclusão**: **OK**.

---

## 5. `pll_locked` (clk → clk) — **OK**

`pll_locked` é gerado em `minisoc_pll_mock` no domínio `clk` e consumido por `minisoc_spi_core` (clk), `minisoc_sys_reset` (clk + sys_clk), e `minisoc_top` (via conexão direta). **Não cruza domínio real** (mesmo clock na origem e destino primário). No `minisoc_sys_reset`, `pll_locked` é amostrado combinacionalmente como parte do `arst_n` (assert assíncrono) — coberto pelo item 3.4.

**Conclusão**: **OK**.

---

## 6. Recomendações para Issue 6

| ID | Correção | Prioridade |
|---|---|---|
| V-1 | `cmd_start`: substituir pulso por **toggle-handshake** (`start_toggle` + 2FF + edge detect em sys_clk) | **Alta** |
| V-2 | `status_*`: adicionar **2FF** em cada bit no lado clk (ou bundle com toggle) | **Alta** |
| V-3 | `cfg_*`: adicionar **2FF** em cada sinal no lado sys_clk (formalização; funcional já OK) | Média |
| V-4 | Adicionar **SVA** que verifique `mem_sel_aes` só muda com AES `ST_IDLE` e SPI ocioso | Média |
| V-5 | Estender e2e para `pll_div_sel ∈ {÷2, ÷4, ÷8}` após as correções | Alta (após V-1/V-2) |

**Sem V-1 e V-2**, o RTL v1.0 **não deve ser liberado** para as fases seguintes (baseline). A tag `rtl-v1.0` na Issue 7 deve ser criada **após** a Issue 6.

---

## 7. Assinatura

- [x] 3 domínios analisados (`spi_sclk × clk`, `clk × sys_clk`, `mem_clk × sys_clk`)
- [x] Cada CDC classificado (OK / justificado / violação)
- [x] MTBF calculado para o 2FF de `frame_valid_toggle`
- [x] Larguras de pulso analisadas (`cmd_start` → violação; `frame_valid_toggle` → OK)
- [x] Caminho de comando e de status em `clk × sys_clk` documentados
- [x] Troca de ownership em `mem_clk × sys_clk` documentada
- [x] 2 violações identificadas com correção proposta para Issue 6
- [x] Nenhuma violação sem justificativa ou plano de correção
```
