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
