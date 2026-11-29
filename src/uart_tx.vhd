-------------------------------------------------------------------------------
-- Файл      : uart_tx.vhd
-- Проєкт    : АПКС, лабораторна робота №3, варіант 1 (UART, VHDL)
-- Автор     : Бущак Є.В., КІ-406
-- Опис      : Передавач UART, формат кадру 8N1:
--             1 старт-біт ('0'), 8 біт даних (молодшим бітом уперед),
--             без біта парності, 1 стоп-біт ('1').
--             Керується скінченним автоматом IDLE -> START -> DATA -> STOP.
--             Тривалість кожного біта = 16 стробів tick_i від baud_gen.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tx is
    port (
        clk_i      : in  std_logic;                     -- системний такт
        rst_i      : in  std_logic;                     -- синхронний скид, '1'
        tick_i     : in  std_logic;                     -- строб 16 x baud
        tx_start_i : in  std_logic;                     -- запит на передачу (1 такт)
        tx_data_i  : in  std_logic_vector(7 downto 0);  -- байт для передачі
        tx_o       : out std_logic;                     -- послідовний вихід TxD
        tx_busy_o  : out std_logic;                     -- '1' - іде передача кадру
        tx_done_o  : out std_logic                      -- імпульс: кадр передано
    );
end entity uart_tx;

architecture rtl of uart_tx is
    -- Стани автомата передавача
    type t_state is (S_IDLE, S_START, S_DATA, S_STOP);
    signal state    : t_state := S_IDLE;

    -- tick_cnt - лічильник стробів у біті (0..15), bit_idx - номер біта даних (0..7),
    -- shreg - зсувний регістр даних
    signal tick_cnt : unsigned(3 downto 0)         := (others => '0');
    signal bit_idx  : unsigned(2 downto 0)         := (others => '0');
    signal shreg    : std_logic_vector(7 downto 0) := (others => '0');
    signal tx_reg   : std_logic := '1';  -- регістр виходу (лінія в спокої = '1')
    signal done_reg : std_logic := '0';  -- регістр імпульсу завершення
begin

    p_fsm : process (clk_i)
    begin
        if rising_edge(clk_i) then
            done_reg <= '0';                    -- за замовчуванням імпульсу немає
            if rst_i = '1' then
                state    <= S_IDLE;
                tick_cnt <= (others => '0');
                bit_idx  <= (others => '0');
                shreg    <= (others => '0');
                tx_reg   <= '1';
            else
                case state is
                    ---------------------------------------------------------
                    when S_IDLE =>                 -- лінія в спокої
                        tx_reg <= '1';
                        if tx_start_i = '1' then
                            shreg    <= tx_data_i; -- фіксуємо байт
                            tick_cnt <= (others => '0');
                            state    <= S_START;
                        end if;
                    ---------------------------------------------------------
                    when S_START =>                -- старт-біт, 16 стробів
                        tx_reg <= '0';
                        if tick_i = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                bit_idx  <= (others => '0');
                                state    <= S_DATA;
                            else
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                    ---------------------------------------------------------
                    when S_DATA =>                 -- 8 біт даних, LSB first
                        tx_reg <= shreg(0);
                        if tick_i = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                shreg    <= '0' & shreg(7 downto 1); -- зсув вправо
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
                    when S_STOP =>                 -- стоп-біт, 16 стробів
                        tx_reg <= '1';
                        if tick_i = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                done_reg <= '1';
                                state    <= S_IDLE;
                            else
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                end case;
            end if;
        end if;
    end process p_fsm;

    tx_o      <= tx_reg;
    tx_busy_o <= '0' when state = S_IDLE else '1';
    tx_done_o <= done_reg;

end architecture rtl;
