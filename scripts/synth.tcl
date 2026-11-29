# Пакетний синтез і звіти Vivado (non-project mode)
# Запуск:  vivado -mode batch -source scripts/synth.tcl
set part xc7a35tcpg236-1
file mkdir reports
read_vhdl [list src/baud_gen.vhd src/uart_tx.vhd src/uart_rx.vhd src/uart_top.vhd]
read_xdc  constr/uart_top.xdc
synth_design -top uart_top -part $part
opt_design
place_design
route_design
report_utilization     -file reports/utilization.rpt
report_timing_summary  -file reports/timing_summary.rpt
report_timing -max_paths 5 -file reports/timing_paths.rpt
# Fmax = 1 / (T - WNS)
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set fmax [expr {1000.0 / (10.0 - $wns)}]
puts [format "WNS = %.3f ns, Fmax = %.1f MHz" $wns $fmax]
