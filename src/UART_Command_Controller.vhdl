library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity UART_Command_Controller is
    Port (
        CLK             : in  STD_LOGIC;
        RX_DV           : in  STD_LOGIC;
        RX_Byte         : in  STD_LOGIC_VECTOR (7 downto 0);
        
        TX_Active       : in  STD_LOGIC;
        TX_Done         : in  STD_LOGIC;
        TX_DV           : out STD_LOGIC;
        TX_Byte         : out STD_LOGIC_VECTOR (7 downto 0);

        i_Real_Temp     : in signed(15 downto 0);
        i_Set_Temp      : in signed(15 downto 0);
        i_RF_Val        : in std_logic_vector(7 downto 0);
        i_Alarm_Active  : in std_logic;
        i_Msg_Status    : in std_logic;
        
        -- Voltage input in Millivolts (0 to 1250)
        i_Voltage_mV    : in std_logic_vector(11 downto 0) 
    );
end UART_Command_Controller;

architecture Behavioral of UART_Command_Controller is

    type t_SM is (
        IDLE, 
        ECHO_REQ, ECHO_WAIT_BUSY, ECHO_WAIT_IDLE,
        EVALUATE_CMD, 
        CR1_REQ, CR1_WAIT, LF1_REQ, LF1_WAIT,
        SEND_MSG_REQ, SEND_MSG_WAIT_BUSY, SEND_MSG_WAIT_IDLE, 
        CR2_REQ, CR2_WAIT, LF2_REQ, LF2_WAIT,
        PROMPT_REQ, PROMPT_WAIT_BUSY, PROMPT_WAIT_IDLE
    );
    signal state : t_SM := PROMPT_REQ;

    signal cmd_buffer : string(1 to 16) := (others => ' ');
    signal cmd_len    : integer range 0 to 16 := 0;

    signal msg_ptr    : integer range 1 to 128 := 1;
    signal current_msg : string(1 to 128) := (others => ' ');
    signal msg_len    : integer range 0 to 128 := 0;

    constant prompt_str : string(1 to 2) := "> ";
    signal prompt_ptr   : integer range 1 to 3 := 1;

    -- Convert 3-digit Integer to String (0-999)
    function int_to_str(val : integer) return string is
        variable v_temp : integer;
        variable v_str  : string(1 to 3);
    begin
        v_temp := abs(val);
        v_str(3) := character'val((v_temp mod 10) + 48);
        v_temp := v_temp / 10;
        v_str(2) := character'val((v_temp mod 10) + 48);
        v_temp := v_temp / 10;
        v_str(1) := character'val((v_temp mod 10) + 48);
        return v_str;
    end function;

    -- Convert 4-digit Integer to String (0-9999)
    -- Used for Voltage
    function int_to_str4(val : integer) return string is
        variable v_temp : integer;
        variable v_str  : string(1 to 4);
    begin
        v_temp := abs(val);
        v_str(4) := character'val((v_temp mod 10) + 48);
        v_temp := v_temp / 10;
        v_str(3) := character'val((v_temp mod 10) + 48);
        v_temp := v_temp / 10;
        v_str(2) := character'val((v_temp mod 10) + 48);
        v_temp := v_temp / 10;
        v_str(1) := character'val((v_temp mod 10) + 48);
        return v_str;
    end function;

begin

    process(CLK)
        variable v_num_str : string(1 to 3);
        variable v_volt_str : string(1 to 4);
    begin
        if rising_edge(CLK) then
            TX_DV <= '0';

            case state is
                
                -- 1. IDLE
                when IDLE =>
                    if RX_DV = '1' then
                        if RX_Byte = x"0D" then -- Enter Key
                            state <= EVALUATE_CMD;
                        elsif RX_Byte = x"08" or RX_Byte = x"7F" then -- Backspace
                            if cmd_len > 0 then
                                cmd_len <= cmd_len - 1;
                            end if;
                        elsif unsigned(RX_Byte) >= 32 and unsigned(RX_Byte) <= 126 then -- Valid Char
                            if cmd_len < 16 then
                                cmd_len <= cmd_len + 1;
                                cmd_buffer(cmd_len + 1) <= character'val(to_integer(unsigned(RX_Byte)));
                            end if;
                            TX_Byte <= RX_Byte; -- Echo character
                            state   <= ECHO_REQ;
                        end if;
                    end if;

                -- ECHO SEQUENCE
                when ECHO_REQ =>
                    TX_DV <= '1';
                    state <= ECHO_WAIT_BUSY;
                when ECHO_WAIT_BUSY =>
                    if TX_Active = '1' then state <= ECHO_WAIT_IDLE; end if;
                when ECHO_WAIT_IDLE =>
                    if TX_Active = '0' then state <= IDLE; end if;

                -- 2. EVALUATE COMMAND
                when EVALUATE_CMD =>
                    msg_ptr <= 1;
                    
                    -- == PATRIK (some interesting and funny things haha) ==
                    if cmd_len >= 6 and cmd_buffer(1 to 6) = "patrik" then
                        current_msg(1 to 70) <= " Yo what' up, what's up, this is Swedish tiger, what can i do for you!";
                        msg_len <= 70;

                    -- == STATUS (Updated with Voltage) ==
                    elsif cmd_len >= 6 and cmd_buffer(1 to 6) = "status" then
                        current_msg(1 to 7)   <= "Temp:  ";
                        v_num_str := int_to_str(to_integer(i_Real_Temp));
                        current_msg(8 to 10)  <= v_num_str;
                        current_msg(11 to 18) <= "C Set:  ";
                        v_num_str := int_to_str(to_integer(i_Set_Temp));
                        current_msg(19 to 21) <= v_num_str;
                        current_msg(22 to 29) <= "C Alarm:";
                        if i_Alarm_Active = '1' then current_msg(30 to 32) <= "ON "; else current_msg(30 to 32) <= "OFF"; end if;
                        current_msg(33 to 37) <= " RF: ";
                        v_num_str := int_to_str(to_integer(unsigned(i_RF_Val)));
                        current_msg(38 to 40) <= v_num_str;
                        
                        -- Add Voltage info to status
                        current_msg(41 to 47) <= " Volt: ";
                        v_volt_str := int_to_str4(to_integer(unsigned(i_Voltage_mV)));
                        -- Format: X.XXXV
                        current_msg(48) <= v_volt_str(1);
                        current_msg(49) <= '.';
                        current_msg(50) <= v_volt_str(2);
                        current_msg(51) <= v_volt_str(3);
                        current_msg(52) <= v_volt_str(4);
                        current_msg(53) <= 'V';

                        msg_len <= 53;

                    -- == VOLT ==
                    elsif cmd_len >= 4 and cmd_buffer(1 to 4) = "volt" then
                        current_msg(1 to 9) <= "Voltage: ";
                        v_volt_str := int_to_str4(to_integer(unsigned(i_Voltage_mV)));
                        
                        -- Format "1250" to "1.250V"
                        current_msg(10) <= v_volt_str(1);
                        current_msg(11) <= '.';
                        current_msg(12) <= v_volt_str(2);
                        current_msg(13) <= v_volt_str(3);
                        current_msg(14) <= v_volt_str(4);
                        current_msg(15) <= 'V';
                        msg_len <= 15;

                    -- == TEMP ==
                    elsif cmd_len >= 4 and cmd_buffer(1 to 4) = "temp" then
                        current_msg(1 to 11) <= "Real Temp: ";
                        v_num_str := int_to_str(to_integer(i_Real_Temp));
                        current_msg(12 to 14) <= v_num_str;
                        current_msg(15) <= 'C';
                        msg_len <= 15;

                    -- == RF ==
                    elsif cmd_len >= 2 and cmd_buffer(1 to 2) = "rf" then
                        current_msg(1 to 10) <= "RF Value: ";
                        v_num_str := int_to_str(to_integer(unsigned(i_RF_Val)));
                        current_msg(11 to 13) <= v_num_str;
                        msg_len <= 13;

                    -- == SET ==
                    elsif cmd_len >= 3 and cmd_buffer(1 to 3) = "set" then
                        current_msg(1 to 10) <= "Set Temp: ";
                        v_num_str := int_to_str(to_integer(i_Set_Temp));
                        current_msg(11 to 13) <= v_num_str;
                        current_msg(14) <= 'C';
                        msg_len <= 14;

                    -- == CLEAR ==
                    elsif cmd_len >= 5 and cmd_buffer(1 to 5) = "clear" then
                        -- ANSI Escape: Clear + Home
                        current_msg(1) <= character'val(27);
                        current_msg(2) <= '['; current_msg(3) <= '2'; current_msg(4) <= 'J';
                        current_msg(5) <= character'val(27);
                        current_msg(6) <= '['; current_msg(7) <= 'H';
                        msg_len <= 7;
                        
                    -- == UNKNOWN ==
                    else
                        current_msg(1 to 17) <= "Unknown Command  ";
                        msg_len <= 17;
                    end if;
                    
                    cmd_len <= 0; 
                    state <= CR1_REQ;

                -- 3. PRINTING SEQUENCE (Carriage Return + Line Feed)
                when CR1_REQ => TX_Byte <= x"0D"; TX_DV <= '1'; state <= CR1_WAIT;
                when CR1_WAIT => if TX_Active = '1' then state <= LF1_REQ; end if;
                when LF1_REQ => if TX_Active = '0' then TX_Byte <= x"0A"; TX_DV <= '1'; state <= LF1_WAIT; end if;
                when LF1_WAIT => if TX_Active = '1' then state <= SEND_MSG_REQ; end if;

                -- Send the actual Message character by character
                when SEND_MSG_REQ =>
                    if TX_Active = '0' then 
                        if msg_ptr <= msg_len then
                            TX_Byte <= std_logic_vector(to_unsigned(character'pos(current_msg(msg_ptr)), 8));
                            TX_DV   <= '1'; 
                            state   <= SEND_MSG_WAIT_BUSY;
                        else
                            state <= CR2_REQ;
                        end if;
                    end if;

                when SEND_MSG_WAIT_BUSY => if TX_Active = '1' then state <= SEND_MSG_WAIT_IDLE; end if;
                when SEND_MSG_WAIT_IDLE => if TX_Active = '0' then msg_ptr <= msg_ptr + 1; state <= SEND_MSG_REQ; end if;

                -- Post-Message CR+LF
                when CR2_REQ => TX_Byte <= x"0D"; TX_DV <= '1'; state <= CR2_WAIT;
                when CR2_WAIT => if TX_Active = '1' then state <= LF2_REQ; end if;
                when LF2_REQ => if TX_Active = '0' then TX_Byte <= x"0A"; TX_DV <= '1'; state <= LF2_WAIT; end if;
                when LF2_WAIT => if TX_Active = '1' then prompt_ptr <= 1; state <= PROMPT_REQ; end if;

                -- Print Prompt "> " (for good looking)
                when PROMPT_REQ =>
                    if TX_Active = '0' then
                        if prompt_ptr <= 2 then
                             TX_Byte <= std_logic_vector(to_unsigned(character'pos(prompt_str(prompt_ptr)), 8));
                             TX_DV <= '1';
                             state <= PROMPT_WAIT_BUSY;
                        else
                             state <= IDLE;
                        end if;
                    end if;

                when PROMPT_WAIT_BUSY => if TX_Active = '1' then state <= PROMPT_WAIT_IDLE; end if;
                when PROMPT_WAIT_IDLE => if TX_Active = '0' then prompt_ptr <= prompt_ptr + 1; state <= PROMPT_REQ; end if;

                when others => state <= IDLE;
            end case;
        end if;
    end process;
end Behavioral;