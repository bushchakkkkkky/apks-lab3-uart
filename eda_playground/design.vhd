-------------------------------------------------------------------------------
-- Файл      : baud_gen.vhd
-- Проєкт    : АПКС, лабораторна робота №3, варіант 1 (UART, VHDL)
-- Автор     : Бущак Є.В., КІ-406
-- Опис      : Дільник тактової частоти. Формує одноцикловий строб tick_o
--             з частотою G_BAUD * G_OVERSAMPLE (за замовчуванням
--             115200 * 16 = 1 843 200 Гц) з системного такту G_CLK_FREQ.
--             Строб використовують і передавач (16 стробів = 1 біт),
--             і приймач (16-кратна передискретизація лінії RxD).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity baud_gen is
    generic (
        G_CLK_FREQ   : positive := 100_000_000;  -- частота системного такту, Гц
        G_BAUD       : positive := 115_200;      -- бодова швидкість, біт/с
        G_OVERSAMPLE : positive := 16            -- коефіцієнт передискретизації
    );
    port (
        clk_i  : in  std_logic;   -- системний тактовий сигнал
        rst_i  : in  std_logic;   -- синхронний скид, активний '1'
        tick_o : out std_logic    -- строб тривалістю 1 такт, f = G_BAUD*G_OVERSAMPLE
    );
end entity baud_gen;

architecture rtl of baud_gen is
    -- Коефіцієнт ділення з округленням до найближчого цілого:
    -- (100e6 + 921600) / 1843200 = 54  ->  фактично 1 851 851 Гц, похибка +0,47 %
    constant C_DIV : positive :=
        (G_CLK_FREQ + (G_BAUD * G_OVERSAMPLE) / 2) / (G_BAUD * G_OVERSAMPLE);

    signal cnt  : natural range 0 to C_DIV - 1 := 0;  -- лічильник тактів
    signal tick : std_logic := '0';                    -- внутрішній строб
begin

    -- Лічильник за модулем C_DIV; на останньому значенні видає строб
    p_div : process (clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_i = '1' then
                cnt  <= 0;
                tick <= '0';
            elsif cnt = C_DIV - 1 then
                cnt  <= 0;
                tick <= '1';
            else
                cnt  <= cnt + 1;
                tick <= '0';
            end if;
        end if;
    end process p_div;

    tick_o <= tick;

end architecture rtl;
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
