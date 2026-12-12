# Nota de Decisão: Uso de Blackboxes na Síntese (S8-4)

## Contexto
Durante a fase de elaboração (S8-1), observou-se que a ferramenta Design Compiler inferiu 32.800 registradores para o módulo `minisoc_memory`, pois ele é um modelo comportamental de array. Além disso, o `minisoc_pll_mock` contém lógica comportamental que não representa uma macro física real. 

## Decisão
Para a síntese de baseline (RTL v1.0), decidiu-se substituir ambos os módulos por **Blackboxes** (caixas pretas) com interfaces idênticas às originais.

### 1. `minisoc_memory`
- **Motivo:** Na implementação física, esta memória será substituída por uma macro SRAM (Memory Compiler) ou chapa de silício. Sintetizar os flip-flops comportamentais distorceria completamente o relatório de área e a análise de timing.
- **Ação:** O arquivo `minisoc_memory_bb.v` foi criado e a instância foi marcada com `set_dont_touch`.

### 2. `minisoc_pll_mock`
- **Motivo:** O PLL é um modelo de integração (RTL mock). Em silício, será um IP analógico/macro. Sintetizar a lógica de contadores e divisores em células padrão não representa a realidade física e polui o relatório de área.
- **Ação:** O arquivo `minisoc_pll_mock_bb.v` foi criado e a instância foi marcada com `set_dont_touch`. O pino de saída `sys_clk` continua visível para as constraints do SDC.

## Impacto
- O `minisoc_mem_mux` **não** foi transformado em blackbox, pois é uma lógica combinacional de roteamento que faz parte do SoC e precisa ser sintetizada.
- A integridade dos sincronizadores de CDC (`(* async_reg *)`) nos módulos vizinhos foi mantida.
- O relatório de área pós-síntese agora refletirá apenas a lógica real do AES, SPI e controle.