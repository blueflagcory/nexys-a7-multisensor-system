library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity rf_transmitter is
    Generic (
        CLK_FREQ    : integer := 100_000_000;
        BAUD_RATE   : integer := 1000 -- 1kbps
    );
    Port (
        CLK       : in  STD_LOGIC;
        RESETN    : in  STD_LOGIC;
        ENABLE    : in  STD_LOGIC; -- Must be High to transmit
        DATA_IN   : in  STD_LOGIC_VECTOR(7 downto 0);
        
        RF_PIN    : out STD_LOGIC;
        TX_BUSY   : out STD_LOGIC -- Debug signal for LED
    );
end rf_transmitter;

architecture Behavioral of rf_transmitter is
    
    constant DIVIDER_MAX : integer := CLK_FREQ / BAUD_RATE;
    signal timer         : integer range 0 to DIVIDER_MAX := 0;
    signal baud_tick     : std_logic := '0';

    type state_type is (IDLE, START, DATA, STOP, WAIT_DELAY);
    signal state : state_type := IDLE;
    
    signal bit_idx : integer range 0 to 7 := 0;
    signal tx_buf  : std_logic_vector(7 downto 0) := (others => '0');
    signal rf_reg  : std_logic := '0';
    signal busy_reg: std_logic := '0';
    
    signal delay_ctr : integer range 0 to 50 := 0; -- Delay between packets //Patrik

begin

    -- Baud rate Generator //Patrik
    process(CLK)
    begin
        if rising_edge(CLK) then
            if RESETN = '0' then
                timer <= 0;
                baud_tick <= '0';
            else
                if timer >= DIVIDER_MAX - 1 then
                    timer <= 0;
                    baud_tick <= '1';
                else
                    timer <= timer + 1;
                    baud_tick <= '0';
                end if;
            end if;
        end if;
    end process;

    -- State Machine that iterate the process of sending the bits wirelessly via 433 MHZ //Patrik
    process(CLK)
    begin
        if rising_edge(CLK) then
            if RESETN = '0' then
                state <= IDLE;
                rf_reg <= '0';
                busy_reg <= '0';
            else
                if baud_tick = '1' then
                    case state is
                        when IDLE =>
        
                            -- If Enable is high, grab data and start Transmit if Enable is '1' (continuous stream) //Patrik
                            if ENABLE = '1' then
                                tx_buf <= DATA_IN;
                                state <= START;
                                busy_reg <= '1'; -- Turn on LED //Patrik
                            else
                                rf_reg <= '0';
                                busy_reg <= '0';
                            end if;

                        when START =>
                            rf_reg <= '1'; -- Start Bit High //Patrik
                            state <= DATA;
                            bit_idx <= 0;

                        when DATA =>
                            rf_reg <= tx_buf(bit_idx);
                            if bit_idx = 7 then
                                state <= STOP;
                            else
                                bit_idx <= bit_idx + 1;
                            end if;

                        when STOP =>
                            rf_reg <= '0'; -- Stop Bit Low //Patrik
                            state <= WAIT_DELAY;
                            delay_ctr <= 0;

                        when WAIT_DELAY =>
                            rf_reg <= '0';
                            busy_reg <= '0'; -- Turn off led during delay //Patrik
                            -- Wait 20 baud ticks (20ms) before next packet transmission //Patrik
                            if delay_ctr > 20 then
                                state <= IDLE;
                            else
                                delay_ctr <= delay_ctr + 1;
                            end if;
                    end case;
                end if;
            end if;
        end if;
    end process;

    RF_PIN <= rf_reg;
    TX_BUSY <= busy_reg;

end Behavioral;