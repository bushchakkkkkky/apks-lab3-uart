-------------------------------------------------------------------------------
-- Файл      : tb_uart.vhd
-- Проєкт    : АПКС, лабораторна робота №3, варіант 1 (UART, VHDL)
-- Автор     : Бущак Є.В., КІ-406
-- Опис      : Самоперевірний тестбенч для uart_top.
--   * генерує такт C_CLK_FREQ і синхронний скид;
--     У EDA Playground розмір файлу осцилограм обмежений, тому для
--     симуляції обрано такт 3,6864 МГц (= 32 x 115200, коефіцієнт
--     ділення 2, швидкість рівно 115200). Для перевірки конфігурації
--     100 МГц достатньо змінити C_CLK_FREQ на 100_000_000.
--   * p_tx_stim  - подає байти на паралельний вхід передавача;
--   * p_tx_mon   - незалежний "зовнішній приймач": ловить кадри на TxD
--                  з ідеальним періодом біта 1/115200 с і порівнює байти;
--   * p_rx_drive - імітує зовнішній пристрій, що передає кадри на RxD
--                  (у тому числі кадр із хибним стоп-бітом);
--   * p_rx_check - порівнює rx_data_o з очікуваними байтами.
--   TX і RX перевіряються одночасно (повний дуплекс).
--   Стандарт VHDL-93; симуляція завершується сама (зупинка такту).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_uart is
end entity tb_uart;

architecture sim of tb_uart is
    constant C_CLK_FREQ : positive := 3_686_400;           -- такт симуляції, Гц
    constant C_BAUD     : positive := 115_200;
    constant C_CLK_PER  : time     := 1 sec / C_CLK_FREQ;  -- 271,27 нс
    constant C_BIT      : time     := 1_000_000_000 ns / C_BAUD;  -- 8680,56 нс

    type t_byte_arr is array (natural range <>) of std_logic_vector(7 downto 0);

    -- Байти для передавача: 0x55, 0x00, 0xFF та ASCII-рядок "KI-406"
    constant C_TX_VEC : t_byte_arr := (
        x"55", x"00", x"FF", x"4B", x"49", x"2D", x"34", x"30", x"36");
    -- Байти "зовнішнього пристрою" для приймача: 0xA5 та ASCII "Bushchak"
    constant C_RX_VEC : t_byte_arr := (
        x"A5", x"42", x"75", x"73", x"68", x"63", x"68", x"61", x"6B");
    -- Байт, що передається з хибним стоп-бітом (перевірка frame error)
    constant C_BAD_BYTE : std_logic_vector(7 downto 0) := x"3C";

    -- Перетворення байта в рядок з двох шістнадцяткових цифр для звіту
    function to_hex (b : std_logic_vector(7 downto 0)) return string is
        constant C_DIG : string(1 to 16) := "0123456789ABCDEF";
        variable s     : string(1 to 2);
    begin
        s(1) := C_DIG(to_integer(unsigned(b(7 downto 4))) + 1);
        s(2) := C_DIG(to_integer(unsigned(b(3 downto 0))) + 1);
        return s;
    end function;

    -- Сигнали DUT
    signal clk          : std_logic := '0';
    signal rst          : std_logic := '1';
    signal tx_start     : std_logic := '0';
    signal tx_data      : std_logic_vector(7 downto 0) := (others => '0');
    signal tx_busy      : std_logic;
    signal tx_done      : std_logic;
    signal rx_data      : std_logic_vector(7 downto 0);
    signal rx_valid     : std_logic;
    signal rx_frame_err : std_logic;
    signal uart_txd     : std_logic;
    signal uart_rxd     : std_logic := '1';

    -- Службові сигнали тестбенча
    signal tx_mon_done  : boolean := false;
    signal rx_drv_done  : boolean := false;
    signal rx_chk_done  : boolean := false;
    signal sim_done     : boolean := false;
    signal tx_errors    : natural := 0;
    signal rx_errors    : natural := 0;
begin

    ---------------------------------------------------------------------------
    -- Тестований модуль
    ---------------------------------------------------------------------------
    dut : entity work.uart_top
        generic map (G_CLK_FREQ => C_CLK_FREQ, G_BAUD => C_BAUD)
        port map (
            clk_i => clk, rst_i => rst,
            tx_start_i => tx_start, tx_data_i => tx_data,
            tx_busy_o => tx_busy, tx_done_o => tx_done,
            rx_data_o => rx_data, rx_valid_o => rx_valid,
            rx_frame_err_o => rx_frame_err,
            uart_txd_o => uart_txd, uart_rxd_i => uart_rxd);

    ---------------------------------------------------------------------------
    -- Такт і скид
    ---------------------------------------------------------------------------
    clk <= not clk after C_CLK_PER / 2 when not sim_done else '0';
    rst <= '1', '0' after 1 us;

    ---------------------------------------------------------------------------
    -- Стимули передавача
    ---------------------------------------------------------------------------
    p_tx_stim : process
    begin
        wait until rst = '0';
        wait for 1 us;
        for i in C_TX_VEC'range loop
            wait until rising_edge(clk);
            while tx_busy = '1' loop
                wait until rising_edge(clk);
            end loop;
            tx_data  <= C_TX_VEC(i);
            tx_start <= '1';
            wait until rising_edge(clk);
            tx_start <= '0';
            wait until rising_edge(clk) and tx_done = '1';
            report "TX: sent byte 0x" & to_hex(C_TX_VEC(i));
        end loop;
        wait;
    end process p_tx_stim;

    ---------------------------------------------------------------------------
    -- Монітор лінії TxD (модель зовнішнього приймача)
    ---------------------------------------------------------------------------
    p_tx_mon : process
        variable v_byte : std_logic_vector(7 downto 0);
        variable v_err  : natural := 0;
    begin
        for i in C_TX_VEC'range loop
            wait until falling_edge(uart_txd);        -- початок старт-біта
            wait for C_BIT / 2;                       -- середина старт-біта
            if uart_txd /= '0' then
                report "TX MON: bad start bit" severity error;
                v_err := v_err + 1;
            end if;
            for b in 0 to 7 loop                      -- 8 біт, LSB first
                wait for C_BIT;
                v_byte(b) := uart_txd;
            end loop;
            wait for C_BIT;                           -- середина стоп-біта
            if uart_txd /= '1' then
                report "TX MON: bad stop bit" severity error;
                v_err := v_err + 1;
            end if;
            if v_byte = C_TX_VEC(i) then
                report "TX MON: OK  got 0x" & to_hex(v_byte);
            else
                report "TX MON: ERROR got 0x" & to_hex(v_byte) &
                       " expected 0x" & to_hex(C_TX_VEC(i)) severity error;
                v_err := v_err + 1;
            end if;
        end loop;
        tx_errors   <= v_err;
        tx_mon_done <= true;
        wait;
    end process p_tx_mon;

    ---------------------------------------------------------------------------
    -- Зовнішній пристрій, що передає дані на RxD
    ---------------------------------------------------------------------------
    p_rx_drive : process
        -- передача одного кадру 8N1; stop_val дозволяє зіпсувати стоп-біт
        procedure uart_send (data : in std_logic_vector(7 downto 0);
                             stop_val : in std_logic) is
        begin
            uart_rxd <= '0';                -- старт-біт
            wait for C_BIT;
            for b in 0 to 7 loop
                uart_rxd <= data(b);        -- біти даних, LSB first
                wait for C_BIT;
            end loop;
            uart_rxd <= stop_val;           -- стоп-біт
            wait for C_BIT;
            uart_rxd <= '1';                -- лінія в спокої
        end procedure;
    begin
        wait until rst = '0';
        wait for 3 us;
        for i in C_RX_VEC'range loop
            uart_send(C_RX_VEC(i), '1');
            wait for C_BIT;                 -- пауза між кадрами 1 біт
        end loop;
        uart_send(C_BAD_BYTE, '0');         -- кадр із помилкою стоп-біта
        wait for 2 * C_BIT;
        rx_drv_done <= true;
        wait;
    end process p_rx_drive;

    ---------------------------------------------------------------------------
    -- Перевірка прийнятих даних
    ---------------------------------------------------------------------------
    p_rx_check : process
        variable v_err : natural := 0;
    begin
        for i in C_RX_VEC'range loop
            wait until rising_edge(clk) and (rx_valid = '1' or rx_frame_err = '1');
            if rx_frame_err = '1' then
                report "RX: unexpected frame error" severity error;
                v_err := v_err + 1;
            elsif rx_data = C_RX_VEC(i) then
                report "RX: OK  got 0x" & to_hex(rx_data);
            else
                report "RX: ERROR got 0x" & to_hex(rx_data) &
                       " expected 0x" & to_hex(C_RX_VEC(i)) severity error;
                v_err := v_err + 1;
            end if;
        end loop;
        -- останній кадр має дати frame error, а не rx_valid
        wait until rising_edge(clk) and (rx_valid = '1' or rx_frame_err = '1');
        if rx_frame_err = '1' and rx_valid = '0' then
            report "RX: OK  frame error detected for byte 0x" & to_hex(C_BAD_BYTE);
        else
            report "RX: ERROR frame error was not detected" severity error;
            v_err := v_err + 1;
        end if;
        rx_errors   <= v_err;
        rx_chk_done <= true;
        wait;
    end process p_rx_check;

    ---------------------------------------------------------------------------
    -- Підсумок і завершення симуляції
    ---------------------------------------------------------------------------
    p_final : process
    begin
        wait until tx_mon_done and rx_drv_done and rx_chk_done;
        wait for 5 us;
        if tx_errors = 0 and rx_errors = 0 then
            report "==== ALL TESTS PASSED: TX " & integer'image(C_TX_VEC'length) &
                   " bytes, RX " & integer'image(C_RX_VEC'length) &
                   " bytes + 1 frame error ====";
        else
            report "==== TESTS FAILED: TX errors = " & integer'image(tx_errors) &
                   ", RX errors = " & integer'image(rx_errors) & " ===="
            severity error;
        end if;
        sim_done <= true;                   -- зупинка такту -> кінець симуляції
        wait;
    end process p_final;

end architecture sim;
