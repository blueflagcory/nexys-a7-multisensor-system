library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

ENTITY tempsensor IS
    GENERIC(
        sys_clk_freq     : INTEGER := 100_000_000;        -- 100MHz for Nexys 4
        temp_sensor_addr : STD_LOGIC_VECTOR(6 DOWNTO 0) := "1001011"
    );
    PORT(
        CLK      : IN    STD_LOGIC;
        RESET    : IN    STD_LOGIC; 
        TMP_SCL  : INOUT STD_LOGIC;
        TMP_SDA  : INOUT STD_LOGIC;
        TEMP_OUT : OUT   signed(15 downto 0);
        RDY      : OUT   std_logic
    );
END tempsensor;

ARCHITECTURE Behavioral OF tempsensor IS
    -- States from the working project
    TYPE machine IS (startstate, setresolution, pausestate, read_data, output_result);
    SIGNAL state           : machine := startstate;
    
    -- Internal Signals
    SIGNAL i2cena          : STD_LOGIC := '0';
    SIGNAL i2caddr         : STD_LOGIC_VECTOR(6 DOWNTO 0);
    SIGNAL i2crw           : STD_LOGIC;
    SIGNAL i2cdatawr       : STD_LOGIC_VECTOR(7 DOWNTO 0);
    SIGNAL i2cdatard       : STD_LOGIC_VECTOR(7 DOWNTO 0);
    SIGNAL i2cbusy         : STD_LOGIC;
    SIGNAL busyprev        : STD_LOGIC;
    SIGNAL tempdata        : STD_LOGIC_VECTOR(15 DOWNTO 0);
    SIGNAL i2c_ack_err     : STD_LOGIC;
    
    -- Counters
    SIGNAL busycnt : INTEGER RANGE 0 TO 3 := 0;
    SIGNAL counter : INTEGER RANGE 0 TO sys_clk_freq/10 := 0;
    
    -- Internal reset for the driver (Active Low)
    SIGNAL rst_n_int : STD_LOGIC;

    COMPONENT i2c_master IS
    GENERIC(
      input_clk : INTEGER;
      bus_clk   : INTEGER
    );
    PORT(
      clk       : IN    STD_LOGIC;
      rst_n     : IN    STD_LOGIC;
      ena       : IN    STD_LOGIC;
      addr      : IN    STD_LOGIC_VECTOR(6 DOWNTO 0);
      rw        : IN    STD_LOGIC;
      data_wr   : IN    STD_LOGIC_VECTOR(7 DOWNTO 0);
      busy      : OUT   STD_LOGIC;
      data_rd   : OUT   STD_LOGIC_VECTOR(7 DOWNTO 0);
      ack_error : BUFFER STD_LOGIC;
      sda       : INOUT STD_LOGIC;
      scl       : INOUT STD_LOGIC
    );
    END COMPONENT;

BEGIN
    -- Create Active Low Reset
    rst_n_int <= NOT RESET;

    -- Instantiate the Engine
    i2c_master_1: i2c_master
    GENERIC MAP(input_clk => sys_clk_freq, bus_clk => 400_000)
    PORT MAP(
        clk => CLK, 
        rst_n => rst_n_int, 
        ena => i2cena, 
        addr => i2caddr,
        rw => i2crw, 
        data_wr => i2cdatawr, 
        busy => i2cbusy,
        data_rd => i2cdatard, 
        ack_error => i2c_ack_err, 
        sda => TMP_SDA, 
        scl => TMP_SCL
    );

    PROCESS(CLK)
    BEGIN
        IF rising_edge(CLK) THEN
            IF RESET = '1' THEN
                counter <= 0;
                i2cena  <= '0';
                busycnt <= 0;
                state <= startstate;
                RDY <= '0';
            ELSE
                CASE state IS
                    -- 1. Wait 100ms on startup
                    WHEN startstate =>
                        IF (counter < sys_clk_freq/10) THEN
                            counter <= counter + 1;
                        ELSE
                            counter <= 0;
                            state <= setresolution;
                        END IF;

                    -- 2. Configure Sensor (Set to 16-bit mode)
                    WHEN setresolution =>
                        busyprev <= i2cbusy;
                        IF (busyprev = '0' AND i2cbusy = '1') THEN
                            busycnt <= busycnt + 1;
                        END IF;
                        
                        CASE busycnt IS
                            WHEN 0 => -- Start Trans: Write Config Reg Address
                                i2cena <= '1';
                                i2caddr <= temp_sensor_addr;
                                i2crw <= '0';
                                i2cdatawr <= "00000011"; -- 0x03 Config Reg
                            WHEN 1 => -- Write Data: 0x80 (16-bit)
                                i2cdatawr <= "10000000"; 
                            WHEN 2 => -- Stop
                                i2cena <= '0';
                                IF (i2cbusy = '0') THEN
                                    busycnt <= 0;
                                    state <= pausestate;
                                END IF;
                            WHEN OTHERS => NULL;
                        END CASE;

                    -- 3. Pause between readings
                    WHEN pausestate =>
                        RDY <= '0'; -- Clear Ready Flag
                        IF (counter < sys_clk_freq/10) THEN -- Wait 100ms
                            counter <= counter + 1;
                        ELSE
                            counter <= 0;
                            state <= read_data;
                        END IF;

                    -- 4. Read Temperature Sequence
                    WHEN read_data =>
                        busyprev <= i2cbusy;
                        IF (busyprev = '0' AND i2cbusy = '1') THEN
                            busycnt <= busycnt + 1;
                        END IF;
                        
                        CASE busycnt IS
                            WHEN 0 => -- Write Pointer: 0x00 (Temp Reg)
                                i2cena <= '1';
                                i2caddr <= temp_sensor_addr;
                                i2crw <= '0';
                                i2cdatawr <= "00000000"; 
                            WHEN 1 => -- Restart + Read
                                i2crw <= '1'; 
                            WHEN 2 => -- Read Byte 1 (MSB)
                                IF (i2cbusy = '0') THEN
                                    tempdata(15 DOWNTO 8) <= i2cdatard;
                                END IF;
                            WHEN 3 => -- Read Byte 2 (LSB) + Stop
                                i2cena <= '0';
                                IF (i2cbusy = '0') THEN
                                    tempdata(7 DOWNTO 0) <= i2cdatard;
                                    busycnt <= 0;
                                    state <= output_result;
                                END IF;
                            WHEN OTHERS => NULL;
                        END CASE;

                    -- 5. Process Data
                    WHEN output_result =>
                        -- Conversion logic adapted for your display:
                        -- Raw Data is in tempdata.
                        -- 16-bit mode: Resolution is 0.0078125 C per LSB (1/128)
                        -- Simple Celsius = Raw / 128
                        TEMP_OUT <= resize(signed(tempdata) / 128, 16);
                        
                        RDY <= '1'; -- Pulse Ready
                        state <= pausestate;

                    WHEN OTHERS =>
                        state <= startstate;
                END CASE;
            END IF;
        END IF;
    END PROCESS;
END Behavioral;