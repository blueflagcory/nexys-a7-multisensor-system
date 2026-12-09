library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mic_driver is
    port (
        CLK        : in  std_logic; 
        M_CLK      : out std_logic; 
        M_DATA     : in  std_logic; 
        M_LRSEL    : out std_logic; 
        AUDIO_OUT  : out std_logic; 
        AUDIO_TICK : out std_logic 
    );
end entity;

architecture rtl of mic_driver is
    -- 100 MHz / (40 * 2) = 1.25 MHz Sample Rate
    constant DIV_LIMIT : integer := 40; 
    signal clk_cnt     : integer range 0 to DIV_LIMIT := 0;
    signal clk_int     : std_logic := '0';
begin
    M_LRSEL   <= '0'; 
    M_CLK     <= clk_int;
    AUDIO_OUT <= M_DATA;

    process(CLK)
    begin
        if rising_edge(CLK) then
            AUDIO_TICK <= '0'; 
            
            if clk_cnt = DIV_LIMIT - 1 then
                clk_cnt <= 0;
                clk_int <= not clk_int; 
                
                if clk_int = '0' then 
                    AUDIO_TICK <= '1'; 
                end if;
            else
                clk_cnt <= clk_cnt + 1;
            end if;
        end if;
    end process;
end architecture;