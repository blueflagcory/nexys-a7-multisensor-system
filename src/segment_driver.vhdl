library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity segment_driver is
    port (
        CLK         : in  std_logic;
        Val_Bottom  : in  signed(15 downto 0); -- "Set" Temp (Right side)
        Val_Top     : in  signed(15 downto 0); -- "Real" Temp (Left side)
        
        Seg_Out     : out std_logic_vector(6 downto 0); -- CA to CG
        DP_Out      : out std_logic;
        AN_Out      : out std_logic_vector(7 downto 0)  -- 8 Anodes
    );
end entity;

architecture rtl of segment_driver is

    -- Constants for Special Chars
    constant CHAR_MINUS : unsigned(3 downto 0) := "1010"; -- 10
    constant CHAR_C     : unsigned(3 downto 0) := "1011"; -- 11
    constant CHAR_BLANK : unsigned(3 downto 0) := "1100"; -- 12

    -- Scanning logic (extended for 8 digits)
    signal scan_div : unsigned(19 downto 0) := (others => '0');
    signal scan_sel : unsigned(2 downto 0) := (others => '0'); -- 3 bits for 8 states

    signal curr_digit_data : unsigned(3 downto 0);
    signal seg_encoding    : std_logic_vector(6 downto 0);
    signal anode_select    : std_logic_vector(7 downto 0);

begin

    -- Scanning Timer
    process(CLK)
    begin
        if rising_edge(CLK) then
            scan_div <= scan_div + 1;
            -- Scan select comes from upper bits to create ~100Hz refresh per digit
            scan_sel <= scan_div(19 downto 17); 
        end if;
    end process;

    -- Multiplexer: Select which data to show based on scan_sel
    -- 0-3: Val_Bottom (Set Temp), 4-7: Val_Top (Real Temp)
    process(scan_sel, Val_Bottom, Val_Top)
        variable temp_val : integer;
        variable is_neg   : boolean;
        variable abs_val  : integer;
    begin
        -- Default
        curr_digit_data <= CHAR_BLANK;

        case scan_sel is
            ------------------------------------------------
            -- LOWER HALF (Right): Set Temperature
            ------------------------------------------------
            when "000" => curr_digit_data <= CHAR_C; -- Pos 0: 'C'
            when "001" => -- Pos 1: Units
                curr_digit_data <= to_unsigned((abs(to_integer(Val_Bottom)) mod 10), 4);
            when "010" => -- Pos 2: Tens
                curr_digit_data <= to_unsigned((abs(to_integer(Val_Bottom)) / 10 mod 10), 4);
            when "011" => -- Pos 3: Sign
                if Val_Bottom < 0 then curr_digit_data <= CHAR_MINUS; 
                else curr_digit_data <= CHAR_BLANK; end if;

            ------------------------------------------------
            -- UPPER HALF (Left): Realtime Temperature
            ------------------------------------------------
            when "100" => curr_digit_data <= CHAR_C; -- Pos 4: 'C'
            when "101" => -- Pos 5: Units
                curr_digit_data <= to_unsigned((abs(to_integer(Val_Top)) mod 10), 4);
            when "110" => -- Pos 6: Tens
                curr_digit_data <= to_unsigned((abs(to_integer(Val_Top)) / 10 mod 10), 4);
            when "111" => -- Pos 7: Sign
                if Val_Top < 0 then curr_digit_data <= CHAR_MINUS; 
                else curr_digit_data <= CHAR_BLANK; end if;

            when others => curr_digit_data <= CHAR_BLANK;
        end case;
    end process;

    -- 7-Segment Decoder
    process(curr_digit_data)
    begin
        case to_integer(curr_digit_data) is
            when 0 => seg_encoding <= "0000001";
            when 1 => seg_encoding <= "1001111";
            when 2 => seg_encoding <= "0010010";
            when 3 => seg_encoding <= "0000110";
            when 4 => seg_encoding <= "1001100";
            when 5 => seg_encoding <= "0100100";
            when 6 => seg_encoding <= "0100000";
            when 7 => seg_encoding <= "0001111";
            when 8 => seg_encoding <= "0000000";
            when 9 => seg_encoding <= "0000100";
            when 10 => seg_encoding <= "1111110"; -- Minus
            when 11 => seg_encoding <= "0110001"; -- 'C'
            when others => seg_encoding <= "1111111"; -- Blank
        end case;
    end process;

    -- Anode Driver
    process(scan_sel)
    begin
        anode_select <= (others => '1'); -- All Off
        anode_select(to_integer(scan_sel)) <= '0'; -- Turn on active digit
    end process;

    -- Output mapping
    Seg_Out <= seg_encoding;
    AN_Out  <= anode_select;
    DP_Out  <= '1';

end architecture;