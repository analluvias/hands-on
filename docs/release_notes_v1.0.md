# MiniSoC AES — RTL v1.0

**Tag**: `rtl-v1.0`
**Data**: 2026-12-03
**Baseline para**: verificação formal, síntese, fases seguintes

## Conteúdo

RTL integrado do MiniSoC AES com:
- 4 blocos integrados: PLL, SPI front-end, motor AES, memória via mux
- Interfaces de topo: CLK, RESET, SPI, MEMORY DATA (§3)
- Módulos entregues:
  - `minisoc_top.sv` (top-level)
  - `minisoc_spi.sv`, `minisoc_spi_rx.sv`, `minisoc_spi_core.sv`, `minisoc_spi_tx.sv`
  - `minisoc_aes_top.sv`, `minisoc_aes_dp.sv`, `minisoc_aes_key_exp.sv`
  - `minisoc_aes_sbox.sv`, `minisoc_aes_inv_sbox.sv`, `minisoc_aes_sub_bytes.sv`,
    `minisoc_aes_inv_sub_bytes.sv`, `minisoc_aes_shift_rows.sv`,
    `minisoc_aes_inv_shift_rows.sv`, `minisoc_aes_mix_columns.sv`,
    `minisoc_aes_inv_mix_columns.sv`, `minisoc_aes_add_round_key.sv`
  - `minisoc_mem_mux.sv`, `minisoc_memory.sv`
  - `minisoc_pll_mock.sv`, `minisoc_sys_reset.sv`

## Modos suportados

| Modo | Encrypt | Decrypt |
|---|---|---|
| ECB (000) | ✓ | ✓ |
| CBC (001) | ✓ | ✓ |
| CTR (101) | ✓ | ✓ (n/a — sempre encrypt) |
| PCBC (010) | — | — |
| CFB (011) | — | — |
| OFB (100) | — | — |

PCBC/CFB/OFB retornam ERROR se configurados (previsto para fase seguinte).

## PLL divisores suportados

`÷1, ÷2, ÷4, ÷8` via `PLL_DIV_SEL[3:2]` do `SYSTEM_CONTROL`.

## Testes validados

| Teste | Resultado |
|---|---|
| `mem_run` (mock memória) | PASS |
| `mem_mux_run` (mux isolado) | PASS |
| `sys_reset_run` (§4.2) | PASS |
| `top_run` (smoke integração) | PASS |
| `cdc_run` (spi_sclk × clk) | PASS |
| `aes_mem_run` (AES + mem, 25 casos) | 25/25 PASS |
| `e2e_run PLL_DIV=1` | 14/14 PASS |
| `e2e_run PLL_DIV=2,4,8` (pós-fix) | 14/14 PASS |

## CDC

- **Violações abertas**: 0
- Relatório completo: `docs/reports/cdc_report.md`
- Sincronizadores aplicados: V-1 (cmd_start toggle + 2FF), V-2 (status 2FF),
  V-3 (cfg 2FF), V-4 (SVA de contrato mem_sel_aes)

## Lint

- Errors: 0
- Warnings triados: ver `docs/reports/w3/lint_triage.md`
- Log: `release_lint.log`

## Top-port

- 11 portas, 0 extras. Ver `docs/reports/w3/top_port_check.md`.

## Limitações conhecidas

- CFB/OFB/PCBC não implementados (reservados Semana 10)
- `minisoc_pll_mock` é comportamental (não modela jitter/ruído)
- `minisoc_memory` é mock comportamental (substituível por SRAM real
  sem alteração no mux nem no top)

## Como reproduzir a validação

```bash
make release_check    # regressão completa (~3 min pós-compile)
make release_lint     # lint com log
./scripts/check_top_ports.sh
```

---

