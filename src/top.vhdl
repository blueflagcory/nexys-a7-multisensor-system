library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- Commented by Patrik Lindstrom in code and during presentation.

entity top is
    port (
        CLK100MHZ : in  std_logic;
        SW        : in  std_logic_vector(15 downto 0);
        
        -- Audio Hardware
        M_CLK     : out std_logic;
        M_DATA    : in  std_logic;
        M_LRSEL   : out std_logic;
        AUD_PWM   : out std_logic;
        AUD_SD    : out std_logic;
        
        -- Temp Sensor & Pmod
        TMP_SCL   : inout std_logic;
        TMP_SDA   : inout std_logic;
        JA        : in  std_logic_vector(1 to 4); 
        JB        : out std_logic_vector(1 to 1);

        -- Accelerometer
        ACL_MISO  : in  std_logic;
        ACL_MOSI  : out std_logic;
        ACL_SCLK  : out std_logic;
        ACL_CSN   : out std_logic;
    
        -- User Interface
        LED       : out std_logic_vector(15 downto 0);
        CA, CB, CC, CD, CE, CF, CG : out std_logic;
        DP : out std_logic;
        AN : out std_logic_vector(7 downto 0);

        -- UART
        UART_TXD_IN  : in  std_logic;
        UART_RXD_OUT : out std_logic;
        
        -- NEW: XADC Input Pins (VAUX3 / JXADC Header)
        XA_N_3       : in  std_logic; 
        XA_P_3       : in  std_logic; 

        -- DDR2 Interface Ports
        ddr2_addr      : out   std_logic_vector(12 downto 0);
        ddr2_ba        : out   std_logic_vector(2 downto 0);
        ddr2_ras_n     : out   std_logic;
        ddr2_cas_n     : out   std_logic;
        ddr2_we_n      : out   std_logic;
        ddr2_ck_p      : out   std_logic_vector(0 downto 0);
        ddr2_ck_n      : out   std_logic_vector(0 downto 0);
        ddr2_cke       : out   std_logic_vector(0 downto 0);
        ddr2_cs_n      : out   std_logic_vector(0 downto 0);
        ddr2_dm        : out   std_logic_vector(1 downto 0);
        ddr2_odt       : out   std_logic_vector(0 downto 0);
        ddr2_dq        : inout std_logic_vector(15 downto 0);
        ddr2_dqs_p     : inout std_logic_vector(1 downto 0);
        ddr2_dqs_n     : inout std_logic_vector(1 downto 0)
    );
end entity;

architecture rtl of top is

    -- Clock signals
    signal clk_200mhz : std_logic;
    signal clk_sdram  : std_logic; 
    signal rst_sdram  : std_logic;

    -- Audio Signals (Cross-domain)
    signal w_m_clk_internal : std_logic;
    signal w_mic_bit_sync   : std_logic;
    signal w_mic_tick_sync  : std_logic;
    signal w_spk_bit        : std_logic;
    signal w_rec_active     : std_logic;
    signal w_play_active    : std_logic;
    signal w_msg_status     : std_logic;

    -- RAM Interface Signals 
    signal w_ram_addr   : std_logic_vector(26 downto 0);
    signal w_ram_dq_i   : std_logic_vector(15 downto 0);
    signal w_ram_dq_o   : std_logic_vector(15 downto 0);
    signal w_ram_cen    : std_logic;
    signal w_ram_oen    : std_logic;
    signal w_ram_wen    : std_logic;
    signal w_ram_ub     : std_logic;
    signal w_ram_lb     : std_logic;

    -- Non-Sink/Source Data Signals aka. not cross routable.
    signal w_set_temp   : signed(15 downto 0);
    signal w_rf_val     : std_logic_vector(7 downto 0); 
    signal w_real_temp  : signed(15 downto 0);
    signal w_sensor_rdy : std_logic;
    signal w_alarm_on   : std_logic;
    signal w_enc_switch : std_logic;
    signal w_tx_busy    : std_logic;
    signal w_motion_detected : std_logic;
    signal r_led_heartbeat : std_logic := '0';
    signal w_seg_vector    : std_logic_vector(6 downto 0);
    signal w_display_val_bottom : signed(15 downto 0);
    signal w_play_cmd   : std_logic;
    signal w_speaker_en : std_logic;
    signal w_tx_active  : std_logic;
    signal w_tx_serial  : std_logic;
    signal w_calib_done : std_logic; 
    
    signal w_voltage_raw : std_logic_vector(11 downto 0);
    signal w_voltage_mv  : std_logic_vector(11 downto 0);

    -- Components
	
    component Ram2Ddr is
       port (
          clk_200MHz_i : in std_logic;
          rst_i        : in std_logic;
          device_temp_i: in std_logic_vector(11 downto 0);
          ui_clk_o     : out std_logic;
          calib_done_o : out std_logic; 
          ram_a        : in std_logic_vector(26 downto 0);
          ram_dq_i     : in std_logic_vector(15 downto 0);
          ram_dq_o     : out std_logic_vector(15 downto 0);
          ram_cen      : in std_logic;
          ram_oen      : in std_logic;
          ram_wen      : in std_logic;
          ram_ub       : in std_logic;
          ram_lb       : in std_logic;
          ddr2_addr    : out std_logic_vector(12 downto 0);
          ddr2_ba      : out std_logic_vector(2 downto 0);
          ddr2_ras_n   : out std_logic;
          ddr2_cas_n   : out std_logic;
          ddr2_we_n    : out std_logic;
          ddr2_ck_p    : out std_logic_vector(0 downto 0);
          ddr2_ck_n    : out std_logic_vector(0 downto 0);
          ddr2_cke     : out std_logic_vector(0 downto 0);
          ddr2_cs_n    : out std_logic_vector(0 downto 0);
          ddr2_dm      : out std_logic_vector(1 downto 0);
          ddr2_odt     : out std_logic_vector(0 downto 0);
          ddr2_dq      : inout std_logic_vector(15 downto 0);
          ddr2_dqs_p   : inout std_logic_vector(1 downto 0);
          ddr2_dqs_n   : inout std_logic_vector(1 downto 0)
       );
    end component;
	
	-- Clock generation component
    component ClkGen
        port (
            clk_in1   : in  std_logic;
            clk_out1  : out std_logic; -- 100 MHz
            clk_out2  : out std_logic; -- 200 MHz
            reset     : in  std_logic;
            locked    : out std_logic
        );
    end component;
	
	--Mic driver component
	
    component mic_driver is 
        port (
            CLK        : in  std_logic; 
            M_CLK      : out std_logic; 
            M_DATA     : in  std_logic; 
            M_LRSEL    : out std_logic; 
            AUDIO_OUT  : out std_logic; 
            AUDIO_TICK : out std_logic
        );
    end component;
    
	-- Attaching the components as describing them as ports.
	
    component speaker_driver is port (AUDIO_IN, ENABLE : in std_logic; AUD_PWM, AUD_SD : out std_logic); end component;
    component tempsensor is port (CLK, RESET : in std_logic; TMP_SCL, TMP_SDA : inout std_logic; TEMP_OUT : out signed(15 downto 0); RDY : out std_logic); end component;
    component segment_driver is port (CLK : in std_logic; Val_Bottom, Val_Top : in signed(15 downto 0); Seg_Out : out std_logic_vector(6 downto 0); DP_Out : out std_logic; AN_Out : out std_logic_vector(7 downto 0)); end component;
    component pmod_encoder is Port (CLK, RESETN, ENC_A, ENC_B, ENC_BTN, ENC_SWT : in STD_LOGIC; TEMP_VAL_OUT : out signed(15 downto 0); RF_VAL_OUT : out STD_LOGIC_VECTOR(7 downto 0)); end component;
    component rf_transmitter is Generic (CLK_FREQ : integer := 100_000_000; BAUD_RATE : integer := 1000); Port (CLK, RESETN, ENABLE : in STD_LOGIC; DATA_IN : in STD_LOGIC_VECTOR(7 downto 0); RF_PIN, TX_BUSY : out STD_LOGIC); end component;
    component accel_driver is Port (CLK, RESETN, ACL_MISO : in STD_LOGIC; ACL_MOSI, ACL_SCLK, ACL_CSN, MOTION_TRIG : out STD_LOGIC); end component;
    
   
    component RS232_System is Port (CLK : in STD_LOGIC; RX_Serial_In : in STD_LOGIC; TX_Serial_Out : out STD_LOGIC; i_Real_Temp : in signed(15 downto 0); i_Set_Temp : in signed(15 downto 0); i_RF_Val : in std_logic_vector(7 downto 0); i_Alarm_Active : in std_logic; i_Msg_Status : in std_logic; i_Voltage_mV : in std_logic_vector(11 downto 0); o_TX_Active_LED : out std_logic);
    end component;

    component audio_recorder is 
        port (
            CLK, REC_BTN, PLAY_BTN, MIC_BIT, MIC_TICK : in std_logic; 
            SPK_BIT : out std_logic; 
            REC_LED, PLAY_LED, o_Msg_Status : out std_logic;
            ram_addr   : out std_logic_vector(26 downto 0);
            ram_data_i : in  std_logic_vector(15 downto 0);
            ram_data_o : out std_logic_vector(15 downto 0);
            ram_cen, ram_wen, ram_oen, ram_ub, ram_lb : out std_logic
        );
    end component;

    --COmponent for handling the ADC for voltage
	
    component xadc_handler is
        Port ( CLK100MHZ, vauxp3, vauxn3 : in STD_LOGIC; voltage_raw : out STD_LOGIC_VECTOR (11 downto 0); drdy : out STD_LOGIC);
    end component;

begin

    w_enc_switch <= JA(4);
    rst_sdram <= not SW(0);

    -- 1. Main clock generation and distribution for other clock domains
    inst_ClkGen: ClkGen
    port map (
      clk_in1        => CLK100MHZ,
      clk_out1       => open, 
      clk_out2       => clk_200mhz, 
      reset          => '0',
      locked         => open
    );

    -- 2. SDRAM Wrapper port map.
    Inst_Ram2Ddr: Ram2Ddr
    port map (
       clk_200MHz_i   => clk_200mhz,
       rst_i          => rst_sdram,
       device_temp_i  => (others => '0'),
       ui_clk_o       => clk_sdram,
       calib_done_o   => w_calib_done, 
       ram_a          => w_ram_addr,
       ram_dq_i       => w_ram_dq_o, 
       ram_dq_o       => w_ram_dq_i, 
       ram_cen        => w_ram_cen,
       ram_oen        => w_ram_oen,
       ram_wen        => w_ram_wen,
       ram_ub         => w_ram_ub,
       ram_lb         => w_ram_lb,
       ddr2_addr => ddr2_addr, ddr2_ba => ddr2_ba, ddr2_ras_n => ddr2_ras_n,
       ddr2_cas_n => ddr2_cas_n, ddr2_we_n => ddr2_we_n, ddr2_ck_p => ddr2_ck_p,
       ddr2_ck_n => ddr2_ck_n, ddr2_cke => ddr2_cke, ddr2_cs_n => ddr2_cs_n,
       ddr2_dm => ddr2_dm, ddr2_odt => ddr2_odt, ddr2_dq => ddr2_dq,
       ddr2_dqs_p => ddr2_dqs_p, ddr2_dqs_n => ddr2_dqs_n
    );

    -- 3. Mic audio that runs on 100Mhz
    inst_mic : mic_driver
    port map (
        CLK => CLK100MHZ, 
        M_CLK => w_m_clk_internal, 
        M_DATA => M_DATA, 
        M_LRSEL => M_LRSEL, 
        AUDIO_OUT => open, 
        AUDIO_TICK => open
    );
    M_CLK <= w_m_clk_internal;

    -- 4. Clock domain process conversion 100MHz -> SDRAM CLK of 200Mhz
    process(clk_sdram)
        variable sync_stages : std_logic_vector(2 downto 0) := (others => '0');
        variable m_clk_sync  : std_logic;
        variable m_clk_old   : std_logic := '0';
    begin
        if rising_edge(clk_sdram) then
            sync_stages := sync_stages(1 downto 0) & w_m_clk_internal;
            m_clk_sync  := sync_stages(2);
            if (m_clk_old = '1' and m_clk_sync = '0') then 
                w_mic_tick_sync <= '1';
                w_mic_bit_sync  <= M_DATA; 
            else
                w_mic_tick_sync <= '0';
            end if;
            m_clk_old := m_clk_sync;
        end if;
    end process;

    -- 5. Recorder
    w_alarm_on <= '1' when ((w_real_temp > w_set_temp) or (w_motion_detected = '1')) else '0';
    w_play_cmd <= SW(15) OR w_alarm_on;
    inst_recorder : audio_recorder
    port map (
        CLK        => clk_sdram, 
        REC_BTN    => SW(1),
        PLAY_BTN   => w_play_cmd,
        MIC_BIT    => w_mic_bit_sync,
        MIC_TICK   => w_mic_tick_sync,
        SPK_BIT    => w_spk_bit,
        REC_LED    => w_rec_active,
        PLAY_LED   => w_play_active,
        o_Msg_Status => w_msg_status,
        ram_addr => w_ram_addr, ram_data_i => w_ram_dq_i, ram_data_o => w_ram_dq_o,
        ram_cen => w_ram_cen, ram_wen => w_ram_wen, ram_oen => w_ram_oen,
        ram_ub => w_ram_ub, ram_lb => w_ram_lb
    );
    w_speaker_en <= w_play_active;
    inst_speaker : speaker_driver
    port map (AUDIO_IN => w_spk_bit, ENABLE => w_speaker_en, AUD_PWM => AUD_PWM, AUD_SD => AUD_SD);

    -- 6. Peripherals
    inst_encoder : pmod_encoder
    port map (CLK => CLK100MHZ, RESETN => '1', ENC_A => JA(1), ENC_B => JA(2), ENC_BTN => JA(3), ENC_SWT => JA(4), TEMP_VAL_OUT => w_set_temp, RF_VAL_OUT => w_rf_val);
    inst_tempsensor : tempsensor 
    port map (CLK => CLK100MHZ, RESET => '0', TMP_SCL => TMP_SCL, TMP_SDA => TMP_SDA, TEMP_OUT => w_real_temp, RDY => w_sensor_rdy);
    inst_rf_tx : rf_transmitter
    generic map (CLK_FREQ => 100_000_000, BAUD_RATE => 1000)
    port map (CLK => CLK100MHZ, RESETN => '1', ENABLE => '1', DATA_IN => w_rf_val, RF_PIN => JB(1), TX_BUSY => w_tx_busy);
    w_display_val_bottom <= w_set_temp when (w_enc_switch = '0') else signed(resize(unsigned(w_rf_val), 16));
    inst_display : segment_driver 
    port map (CLK => CLK100MHZ, Val_Bottom => w_display_val_bottom, Val_Top => w_real_temp, Seg_Out => w_seg_vector, DP_Out => DP, AN_Out => AN);
    inst_accel : accel_driver
    port map (CLK => CLK100MHZ, RESETN => '1', ACL_MISO => ACL_MISO, ACL_MOSI => ACL_MOSI, ACL_SCLK => ACL_SCLK, ACL_CSN => ACL_CSN, MOTION_TRIG => w_motion_detected);
    
    -- XADC AD converter instantiation
    inst_adc : xadc_handler
    port map (
        CLK100MHZ => CLK100MHZ,
        vauxp3    => XA_P_3,
        vauxn3    => XA_N_3,
        voltage_raw => w_voltage_raw,
        drdy      => open
    );

    --Calculate Voltage in mV process (Raw * 1250 / 4096)
    process(CLK100MHZ)
        variable calc_temp : integer;
    begin
        if rising_edge(CLK100MHZ) then
            -- We multiply by 1250 (max mV) and divide by 4096 (12-bit max)
            calc_temp := (to_integer(unsigned(w_voltage_raw)) * 1250) / 4096;
            w_voltage_mv <= std_logic_vector(to_unsigned(calc_temp, 12));
        end if;
    end process;

    -- RS232 Connection
    inst_rs232_group : RS232_System
    port map (
        CLK => CLK100MHZ, RX_Serial_In => UART_TXD_IN, TX_Serial_Out => UART_RXD_OUT,
        i_Real_Temp => w_real_temp, i_Set_Temp => w_set_temp, i_RF_Val => w_rf_val,
        i_Alarm_Active => w_alarm_on, i_Msg_Status => w_msg_status,
        i_Voltage_mV => w_voltage_mv, -- New Signal
        o_TX_Active_LED => w_tx_active
    );
    UART_RXD_OUT <= w_tx_serial;

    -- Led Mapping Process
    process(CLK100MHZ) begin if rising_edge(CLK100MHZ) then if w_sensor_rdy = '1' then r_led_heartbeat <= not r_led_heartbeat; end if; end if; end process;
    LED(0) <= r_led_heartbeat; LED(1) <= w_rec_active; LED(2) <= w_alarm_on; LED(3) <= w_enc_switch;
    LED(4) <= w_tx_busy; LED(5) <= w_motion_detected; LED(6) <= w_tx_active; 
    LED(13 downto 7) <= (others => '0'); 
    LED(14) <= w_calib_done;
    LED(15) <= w_play_active;
    CA <= w_seg_vector(6); CB <= w_seg_vector(5); CC <= w_seg_vector(4);
    CD <= w_seg_vector(3); CE <= w_seg_vector(2); CF <= w_seg_vector(1); CG <= w_seg_vector(0);

end architecture;