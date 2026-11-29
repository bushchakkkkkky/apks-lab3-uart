# АПКС — Лабораторна робота №3, варіант 1: UART на VHDL

Бущак Є.В., група КІ-406

Повнодуплексний UART-контролер формату 8N1 (115200 бод) для ПЛІС.

## Структура
| Папка | Вміст |
|---|---|
| `src/` | `baud_gen.vhd` — дільник частоти (строб ×16), `uart_tx.vhd` — передавач (FSM), `uart_rx.vhd` — приймач (синхронізатор + FSM), `uart_top.vhd` — верхній рівень |
| `sim/` | `tb_uart.vhd` — самоперевірний тестбенч (TX: 0x55, 0x00, 0xFF, "KI-406"; RX: 0xA5, "Bushchak" + кадр із помилкою стоп-біта) |
| `constr/` | `uart_top.xdc` — часове обмеження 100 МГц |
| `scripts/` | `synth.tcl` — синтез і звіти Vivado, `sim_ghdl.sh` — симуляція в GHDL |
| `eda_playground/` | ті самі файли, підготовлені для вставки в EDA Playground |

## Симуляція
Онлайн: https://edaplayground.com/x/9Gdp (Aldec Riviera-PRO, top entity `tb_uart`).

Результат: `==== ALL TESTS PASSED: TX 9 bytes, RX 9 bytes + 1 frame error ====`

У тестбенчі такт 3,6864 МГц (= 32 × 115200, дільник 2), бо EDA Playground обмежує розмір файлу осцилограм.
Для конфігурації 100 МГц змініть константу `C_CLK_FREQ` у `sim/tb_uart.vhd`.
