library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pmod_encoder is
    Port (
        CLK          : in  STD_LOGIC;
        RESETN       : in  STD_LOGIC; -- Active Low (Connect to CPU_RESETN or '1')
        -- Physical Pins
        ENC_A        : in  STD_LOGIC;
        ENC_B        : in  STD_LOGIC;
        ENC_BTN      : in  STD_LOGIC;
        ENC_SWT      : in  STD_LOGIC; -- 0: Temp Mode, 1: RF Mode
        -- Dual Outputs
        TEMP_VAL_OUT : out signed(15 downto 0);      -- To Temperature Logic
        RF_VAL_OUT   : out STD_LOGIC_VECTOR(7 downto 0) -- To RF Transmitter
    );
end pmod_encoder;

architecture Behavioral of pmod_encoder is
    signal enc_a_meta, enc_a_stable : std_logic := '0';
    signal enc_b_meta, enc_b_stable : std_logic := '0';
    signal enc_a_prev  : std_logic := '0';
    
    -- Internal Counters
    signal temp_counter : signed(15 downto 0) := to_signed(25, 16); -- Default start at 25C
    signal rf_counter   : unsigned(7 downto 0) := (others => '0');
    
    signal deb_cnt_a   : integer range 0 to 1000 := 0;
    signal deb_cnt_b   : integer range 0 to 1000 := 0;

begin

    -- Synchronizer and Debouncer
    process(CLK)
    begin
        if rising_edge(CLK) then
            -- Sync
            enc_a_meta <= ENC_A;
            enc_b_meta <= ENC_B;

            -- Debounce A
            if enc_a_meta /= enc_a_stable then
                if deb_cnt_a < 1000 then deb_cnt_a <= deb_cnt_a + 1;
                else enc_a_stable <= enc_a_meta; deb_cnt_a <= 0; end if;
            else deb_cnt_a <= 0; end if;
            
            -- Debounce B
            if enc_b_meta /= enc_b_stable then
                if deb_cnt_b < 1000 then deb_cnt_b <= deb_cnt_b + 1;
                else enc_b_stable <= enc_b_meta; deb_cnt_b <= 0; end if;
            else deb_cnt_b <= 0; end if;
        end if;
    end process;

    -- Quadrature Decoder and Dual Mode Logic
    process(CLK)
    begin
        if rising_edge(CLK) then
            if RESETN = '0' then
                temp_counter <= to_signed(25, 16);
                rf_counter <= (others => '0');
            else
                -- Handle Button Reset based on Mode
                if ENC_BTN = '1' then
                    if ENC_SWT = '0' then
                        temp_counter <= to_signed(25, 16); -- Reset Temp to 25
                    else
                        rf_counter <= (others => '0');     -- Reset RF to 0
                    end if;
                else
                    enc_a_prev <= enc_a_stable;
                    
                    -- Detect Rising Edge of A
                    if (enc_a_prev = '0' and enc_a_stable = '1') then
                        -- Check Mode Switch
                        if ENC_SWT = '0' then
                            -- == TEMPERATURE MODE ==
                            if enc_b_stable = '0' then
                                temp_counter <= temp_counter + 1; -- CW
                            else
                                temp_counter <= temp_counter - 1; -- CCW
                            end if;
                        else
                            -- == RF TRANSMIT MODE ==
                            if enc_b_stable = '0' then
                                rf_counter <= rf_counter + 1; -- CW
                            else
                                rf_counter <= rf_counter - 1; -- CCW
                            end if;
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;

    TEMP_VAL_OUT <= temp_counter;
    RF_VAL_OUT   <= std_logic_vector(rf_counter);

end Behavioral;