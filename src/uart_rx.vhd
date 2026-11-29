-------------------------------------------------------------------------------
-- Файл      : uart_rx.vhd
-- Проєкт    : АПКС, лабораторна робота №3, варіант 1 (UART, VHDL)
-- Автор     : Бущак Є.В., КІ-406
-- Опис      : Приймач UART 8N1 з 16-кратною передискретизацією.
--             1) вхід RxD проходить двотригерний синхронізатор
--                (захист від метастабільності, бо сигнал асинхронний);
--             2) спадаючий фронт у стані IDLE - можливий старт-біт;
--             3) через 8 стробів (середина старт-біта) лінія перевіряється
--                повторно: якщо '1' - це завада, автомат повертається в IDLE;
--             4) далі кожні 16 стробів (середина біта) зчитується біт даних;
--             5) у середині стоп-біта: '1' - байт видається з rx_valid_o,
--                '0' - помилка кадру rx_frame_err_o і очікування спокою лінії.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_rx is
    port (
        clk_i          : in  std_logic;                     -- системний такт
        rst_i          : in  std_logic;                     -- синхронний скид, '1'
        tick_i         : in  std_logic;                     -- строб 16 x baud
        rx_i           : in  std_logic;                     -- послідовний вхід RxD
        rx_data_o      : out std_logic_vector(7 downto 0);  -- прийнятий байт
        rx_valid_o     : out std_logic;                     -- імпульс: байт готовий
        rx_frame_err_o : out std_logic                      -- імпульс: помилка стоп-біта
    );
end entity uart_rx;

architecture rtl of uart_rx is
    -- Стани автомата приймача
    type t_state is (S_IDLE, S_START, S_DATA, S_STOP, S_WAIT_IDLE);
    signal state    : t_state := S_IDLE;

    signal rx_meta  : std_logic := '1';  -- 1-й тригер синхронізатора
    signal rx_sync  : std_logic := '1';  -- 2-й тригер (синхронізований RxD)

    -- tick_cnt - лічильник стробів, bit_idx - номер біта (0..7),
    -- shreg - зсувний регістр, data_reg - вихідний регістр прийнятого байта
    signal tick_cnt : unsigned(3 downto 0)         := (others => '0');
    signal bit_idx  : unsigned(2 downto 0)         := (others => '0');
    signal shreg    : std_logic_vector(7 downto 0) := (others => '0');
    signal data_reg : std_logic_vector(7 downto 0) := (others => '0');
    signal valid_reg: std_logic := '0';
    signal ferr_reg : std_logic := '0';
begin

    -- Двотригерний синхронізатор асинхронного входу
    p_sync : process (clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_i = '1' then
                rx_meta <= '1';
                rx_sync <= '1';
            else
                rx_meta <= rx_i;
                rx_sync <= rx_meta;
            end if;
        end if;
    end process p_sync;

    -- Автомат приймача
    p_fsm : process (clk_i)
    begin
        if rising_edge(clk_i) then
            valid_reg <= '0';                   -- імпульсні виходи за замовчуванням
            ferr_reg  <= '0';
            if rst_i = '1' then
                state    <= S_IDLE;
                tick_cnt <= (others => '0');
                bit_idx  <= (others => '0');
                shreg    <= (others => '0');
                data_reg <= (others => '0');
            else
                case state is
                    ---------------------------------------------------------
                    when S_IDLE =>                 -- чекаємо спадаючий фронт
                        if rx_sync = '0' then
                            tick_cnt <= (others => '0');
                            state    <= S_START;
                        end if;
                    ---------------------------------------------------------
                    when S_START =>                -- перевірка середини старт-біта
                        if tick_i = '1' then
                            if tick_cnt = 7 then
                                tick_cnt <= (others => '0');
                                if rx_sync = '0' then
                                    bit_idx <= (others => '0');
                                    state   <= S_DATA;   -- справжній старт-біт
                                else
                                    state   <= S_IDLE;   -- короткий імпульс-завада
                                end if;
                            else
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                    ---------------------------------------------------------
                    when S_DATA =>                 -- вибірка в середині кожного біта
                        if tick_i = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                shreg    <= rx_sync & shreg(7 downto 1); -- LSB first
                                if bit_idx = 7 then
                                    state <= S_STOP;
                                else
                                    bit_idx <= bit_idx + 1;
                                end if;
                            else
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                    ---------------------------------------------------------
                    when S_STOP =>                 -- перевірка стоп-біта
                        if tick_i = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                if rx_sync = '1' then
                                    data_reg  <= shreg;
                                    valid_reg <= '1';
                                    state     <= S_IDLE;
                                else
                                    ferr_reg  <= '1';
                                    state     <= S_WAIT_IDLE;
                                end if;
                            else
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                    ---------------------------------------------------------
                    when S_WAIT_IDLE =>            -- після помилки чекаємо '1'
                        if rx_sync = '1' then
                            state <= S_IDLE;
                        end if;
                end case;
            end if;
        end if;
    end process p_fsm;

    rx_data_o      <= data_reg;
    rx_valid_o     <= valid_reg;
    rx_frame_err_o <= ferr_reg;

end architecture rtl;
