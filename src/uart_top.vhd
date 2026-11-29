-------------------------------------------------------------------------------
-- Файл      : uart_top.vhd
-- Проєкт    : АПКС, лабораторна робота №3, варіант 1 (UART, VHDL)
-- Автор     : Бущак Є.В., КІ-406
-- Опис      : Верхній рівень UART-контролера: дільник частоти + передавач
--             + приймач. Повнодуплексний обмін, формат 8N1.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity uart_top is
    generic (
        G_CLK_FREQ : positive := 100_000_000;  -- системна частота, Гц
        G_BAUD     : positive := 115_200       -- бодова швидкість, біт/с
    );
    port (
        clk_i          : in  std_logic;                     -- системний такт
        rst_i          : in  std_logic;                     -- синхронний скид, '1'
        -- паралельний інтерфейс передавача
        tx_start_i     : in  std_logic;
        tx_data_i      : in  std_logic_vector(7 downto 0);
        tx_busy_o      : out std_logic;
        tx_done_o      : out std_logic;
        -- паралельний інтерфейс приймача
        rx_data_o      : out std_logic_vector(7 downto 0);
        rx_valid_o     : out std_logic;
        rx_frame_err_o : out std_logic;
        -- послідовні лінії UART
        uart_txd_o     : out std_logic;
        uart_rxd_i     : in  std_logic
    );
end entity uart_top;

architecture structural of uart_top is
    signal tick16 : std_logic;   -- спільний строб 16 x baud
begin

    u_baud : entity work.baud_gen
        generic map (
            G_CLK_FREQ   => G_CLK_FREQ,
            G_BAUD       => G_BAUD,
            G_OVERSAMPLE => 16
        )
        port map (
            clk_i  => clk_i,
            rst_i  => rst_i,
            tick_o => tick16
        );

    u_tx : entity work.uart_tx
        port map (
            clk_i      => clk_i,
            rst_i      => rst_i,
            tick_i     => tick16,
            tx_start_i => tx_start_i,
            tx_data_i  => tx_data_i,
            tx_o       => uart_txd_o,
            tx_busy_o  => tx_busy_o,
            tx_done_o  => tx_done_o
        );

    u_rx : entity work.uart_rx
        port map (
            clk_i          => clk_i,
            rst_i          => rst_i,
            tick_i         => tick16,
            rx_i           => uart_rxd_i,
            rx_data_o      => rx_data_o,
            rx_valid_o     => rx_valid_o,
            rx_frame_err_o => rx_frame_err_o
        );

end architecture structural;
