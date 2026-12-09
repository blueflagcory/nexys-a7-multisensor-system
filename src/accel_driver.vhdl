library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity accel_driver is
    Port (
        CLK         : in  STD_LOGIC;
        RESETN      : in  STD_LOGIC;
        ACL_MISO    : in  STD_LOGIC;
        ACL_MOSI    : out STD_LOGIC;
        ACL_SCLK    : out STD_LOGIC;
        ACL_CSN     : out STD_LOGIC;
        MOTION_TRIG : out STD_LOGIC
    );
end accel_driver;

architecture Behavioral of accel_driver is
    -- States for the SPI State Machine
    type state_type is (
        IDLE,           -- Wait
        START_SPI,      -- Pull CS Low
        TX_BITS,        -- Transmit 8 bits
        TX_END,         -- End of a byte
        RX_BITS,        -- Receive 8 bits
        RX_END,         -- End of reading
        STOP_SPI,       -- Pull CS High
        EVALUATE        -- Check for motion
    );
    signal state : state_type := IDLE;
   
    -- Command Sequences
    -- 0: Init (Write 0x02 to Reg 0x2D) -> Wake up
    -- 1: Read (Read Reg 0x0E) -> Read X Data
    signal phase : integer range 0 to 1 := 0;
   
    -- SPI Helpers
    signal bit_count : integer range 0 to 7 := 7;
    signal byte_count: integer range 0 to 3 := 0;
    signal tx_byte   : std_logic_vector(7 downto 0);
    signal rx_byte   : std_logic_vector(7 downto 0);
   
    -- Clock Divider (100MHz -> 1MHz SPI)
    -- SCLK needs to be slower than system clock
    signal clk_cnt : integer range 0 to 50 := 0;
    signal spi_tick : std_logic := '0';
    signal sclk_reg : std_logic := '0';

    -- Motion Logic
    signal x_curr : signed(7 downto 0) := (others=>'0');
    signal x_prev : signed(7 downto 0) := (others=>'0');
    signal flash_timer : integer := 0;
   
begin

    -- 1. Generate a 2 MHz tick (100 MHz / 50); two ticks per SCLK period -> 1 MHz SCLK
    process(CLK) begin
        if rising_edge(CLK) then
            if clk_cnt = 49 then
                clk_cnt <= 0;
                spi_tick <= '1';
            else
                clk_cnt <= clk_cnt + 1;
                spi_tick <= '0';
            end if;
        end if;
    end process;
   
    ACL_SCLK <= sclk_reg;

    -- 2. Main State Machine
    process(CLK)
    begin
        if rising_edge(CLK) then
            if RESETN = '0' then
                state <= IDLE;
                phase <= 0;
                ACL_CSN <= '1';
                sclk_reg <= '0';
                MOTION_TRIG <= '0';
                flash_timer <= 0;
            elsif spi_tick = '1' then
           
                -- LED Flash Logic (Pulse Stretcher)
                if flash_timer > 0 then
                    flash_timer <= flash_timer - 1;
                    MOTION_TRIG <= '1';
                else
                    MOTION_TRIG <= '0';
                end if;
           
                case state is
               
                    -- Wait State
                    when IDLE =>
                        ACL_CSN <= '1';
                        sclk_reg <= '0';
                        state <= START_SPI;
                       
                    -- Start Transaction (CS LOW)
                    when START_SPI =>
                        ACL_CSN <= '0';
                        byte_count <= 0;
                        bit_count <= 7;
                       
                        -- LOAD FIRST BYTE based on Phase
                        if phase = 0 then
                            tx_byte <= x"0A"; -- Write Command
                        else
                            tx_byte <= x"0B"; -- Read Command
                        end if;
                       
                        state <= TX_BITS;

                    -- Transmit 8 Bits (Bit-Banging)
                    when TX_BITS =>
                        sclk_reg <= '0'; -- Clock Low
                        ACL_MOSI <= tx_byte(bit_count); -- Set Data
                       
                        -- Each bit takes two spi_tick periods: SCLK low (set MOSI) here,
                        -- then SCLK high (slave samples MOSI) in TX_END.
                        state <= TX_END; -- Go to toggle high

                    when TX_END =>
                        sclk_reg <= '1'; -- Clock High (Slave captures data)
                        if bit_count = 0 then
                            bit_count <= 7;
                            -- Decide next byte
                            if byte_count = 0 then -- Just sent Command
                                byte_count <= 1;
                                if phase = 0 then tx_byte <= x"2D"; end if; -- Reg: Power Ct
                                if phase = 1 then tx_byte <= x"08"; end if; -- Reg: X-Data (8MSB)
                                state <= TX_BITS;
                            elsif byte_count = 1 then -- Just sent Address
                                byte_count <= 2;
                                if phase = 0 then
                                    tx_byte <= x"02"; -- Data: Measure Mode
                                    state <= TX_BITS; -- Write Data
                                else
                                    -- Phase 1 is Read, switch to RX
                                    state <= RX_BITS;
                                end if;
                            else
                                state <= STOP_SPI; -- Done writing
                            end if;
                        else
                            bit_count <= bit_count - 1;
                            state <= TX_BITS; -- Next bit
                        end if;

                    -- Receive 8 Bits (Only for Read Phase)
                    when RX_BITS =>
                        sclk_reg <= '0'; -- Clock Low
                        state <= RX_END;
                       
                    when RX_END =>
                        sclk_reg <= '1'; -- Clock High (Data valid)
                        rx_byte(bit_count) <= ACL_MISO; -- Sample MISO
                       
                        if bit_count = 0 then
                            state <= STOP_SPI;
                        else
                            bit_count <= bit_count - 1;
                            state <= RX_BITS;
                        end if;

                    -- End Transaction
                    when STOP_SPI =>
                        sclk_reg <= '0';
                        ACL_CSN <= '1'; -- CS High
                       
                        if phase = 0 then
                            phase <= 1; -- Initialization done, switch to Reading
                            state <= IDLE;
                        else
                            state <= EVALUATE; -- Read done, check data
                        end if;

                    -- Check for Motion
                    when EVALUATE =>
                        x_curr <= signed(rx_byte);
                        -- Simple difference check (sensitivity = 10)
                        if abs(x_curr - x_prev) > 10 then
                            flash_timer <= 20000; -- Hold MOTION_TRIG for 20000 spi_ticks (~10 ms at 2 MHz tick)
                        end if;
                        x_prev <= x_curr;
                        state <= IDLE; -- Loop forever

                end case;
            end if;
        end if;
    end process;
end Behavioral;