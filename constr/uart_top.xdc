## Обмеження для синтезу та часового аналізу uart_top
## Цільова ПЛІС: Xilinx Artix-7 xc7a35tcpg236-1 (Basys 3)
## Номінальна частота системного такту 100 МГц (період 10 нс)
create_clock -name sys_clk -period 10.000 [get_ports clk_i]
