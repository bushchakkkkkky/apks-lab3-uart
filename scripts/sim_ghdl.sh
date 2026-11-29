#!/bin/sh
# Альтернативна симуляція у вільному GHDL + перегляд у GTKWave
set -e
mkdir -p build && cd build
ghdl -a ../src/baud_gen.vhd ../src/uart_tx.vhd ../src/uart_rx.vhd ../src/uart_top.vhd ../sim/tb_uart.vhd
ghdl -e tb_uart
ghdl -r tb_uart --wave=tb_uart.ghw
echo "Waveform: build/tb_uart.ghw  (gtkwave build/tb_uart.ghw)"
