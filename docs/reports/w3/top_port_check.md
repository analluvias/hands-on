# Top-Port Check — RTL v1.0 (Issue 7, Semana 7)

**Data**: 2026-12-03
**Arquivo**: `rtl/minisoc_top/minisoc_top.sv`
**Script**: `scripts/check_top_ports.sh`
**Resultado**: [PASS / FAIL]

## Diff manual contra §3 do Block Guide

| §3 (Block Guide) | minisoc_top | Direção | Largura | OK? |
|---|---|---|---|---|
| CLK | `clk` | in | 1 | [ ] |
| RESET | `rst_n` | in | 1 | [ ] |
| SPI.SCLK | `spi_sclk` | in | 1 | [ ] |
| SPI.CS_N | `spi_cs_n` | in | 1 | [ ] |
| SPI.MOSI | `spi_mosi` | in | 1 | [ ] |
| SPI.MISO | `spi_miso` | out | 1 | [ ] |
| MEMORY.CLK | `mem_clk` | in | 1 | [ ] |
| MEMORY.I_DATA | `mem_i_data` | in | 32 | [ ] |
| MEMORY.I_WR_EN | `mem_i_wr_en` | in | 1 | [ ] |
| MEMORY.I_ADDR | `mem_i_addr` | in | 10 | [ ] |
| MEMORY.O_DATA | `mem_o_data` | out | 32 | [ ] |
| **Nenhuma porta extra** | — | — | — | [ ] |

## Saída do script

Cole aqui o output de `./scripts/check_top_ports.sh`.

## Conclusão

- [ ] 11 portas (5 CLK/RESET/SPI-IF + 5 MEMORY + 1 CLK reference)
- [ ] 0 portas extras
- [ ] Direções e larguras conforme §3