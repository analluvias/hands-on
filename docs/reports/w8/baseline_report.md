# Relatório de Baseline (RTL v1.0 - MiniSoC AES)

## 1. Configuração
- **Ferramenta:** Synopsys Design Compiler X-2025.06
- **Biblioteca:** SAED32 (32nm, TT, 1.05V, 25°C)
- **Macros:** PLL e Memória externas (Blackboxes).

## 2. Métricas de Síntese
- **Área Total:** 101.606 µm².
- **FFs:** 3.564.
- **Células Combinacionais:** 30.242.
- **Macros:** 0 (abstraídas para não distorcer a área).

## 3. Distribuição de Área
- `u_aes` (AES): 92.9% (Destaque para S-boxes e Key Expansion).
- `u_spi`: ~5% (Controle e Shift Registers).
- `u_sys_reset` / `u_mem_mux`: ~2%.

## 4. Status de Timing
| Domínio | Frequência Alvo | Período | Slack (WNS) | Status |
| :--- | :--- | :--- | :--- | :--- |
| `clk` | 2.0 GHz | 0.50 ns | -1.58 ns | **Violado** |
| `sys_clk` | 1.0 GHz | 1.00 ns | -3.23 ns | **Violado** |
| `spi_sclk` | 25 MHz | 40.0 ns | +15.21 ns | OK |
| `mem_clk` | 200 MHz | 5.00 ns | (N/A - interface externa) | OK |

## 5. Status de Potência
- **Potência Dinâmica (estimada):** ~25.4 mW (lógica, clock e FFs).
- **Leakage:** 9.6 mW.
*(Nota: O valor bruto do relatório é inflado por falta de modelo de potência dos blackboxes).*

## 6. Ações e Rastreabilidade
- **Timing do AES:** Requer plano de correção (ver `correction_plan.md`). O caminho crítico atravessa o `key_exp` e as S-boxes.
- **Timing do SPI:** Requer plano de correção para o decodificador de endereço.
- **Latches:** Nenhum latch inferido. RTL validado.