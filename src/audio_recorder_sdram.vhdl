library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity audio_recorder is
    port (
        CLK        : in  std_logic; -- UI CLK (~81 MHz)
        REC_BTN    : in  std_logic;
        PLAY_BTN   : in  std_logic;
        MIC_BIT    : in  std_logic; 
        MIC_TICK   : in  std_logic; -- ~1.25 MHz strobe
        
        SPK_BIT    : out std_logic; 
        REC_LED    : out std_logic;
        PLAY_LED   : out std_logic;
        o_Msg_Status : out std_logic;

        -- Ram2Ddr Wrapper Interface
        ram_addr   : out std_logic_vector(26 downto 0);
        ram_data_i : in  std_logic_vector(15 downto 0);
        ram_data_o : out std_logic_vector(15 downto 0);
        ram_cen    : out std_logic; 
        ram_wen    : out std_logic; 
        ram_oen    : out std_logic; 
        ram_ub     : out std_logic; 
        ram_lb     : out std_logic
    );
end entity;

architecture rtl of audio_recorder is

    -- Memory Address Pointers
    signal addr_ptr     : unsigned(26 downto 0) := (others => '0');
    signal max_rec_addr : unsigned(26 downto 0) := (others => '0');
    signal reset_addr_req : std_logic := '0';

    ----------------------------------------------------------
    -- INfo 1: 8-bit Audio (Decimation = 256)
    -- Sample Rate = 1.25 MHz / 256 = ~4.88 kHz (Walkie-Talkie Quality)
    -- Amplitude Range = 0 to 255 (8-bit) -> Much smoother sound
    ----------------------------------------------------------
    constant DECIMATION_MAX : integer := 255; 
    signal sample_cnt       : integer range 0 to DECIMATION_MAX := 0;
    signal pdm_accum        : integer range 0 to DECIMATION_MAX := 0;
    
    -- Handshake Signals
    signal write_buffer : std_logic_vector(15 downto 0) := (others => '0');
    signal write_pending: std_logic := '0'; 
    signal write_ack    : std_logic := '0';
    
    -- Playback Signals
    signal read_buffer  : std_logic_vector(15 downto 0);
    signal read_req     : std_logic := '0';
    signal read_ready   : std_logic := '0';

    -- PWM Signals (High Speed)
    signal pwm_counter  : unsigned(7 downto 0) := (others => '0');
    signal pwm_duty     : unsigned(7 downto 0) := (others => '0');

    -- State Machines
    type state_mem_t is (MEM_IDLE, MEM_WRITE_ACT, MEM_WRITE_WAIT, MEM_READ_ACT, MEM_READ_WAIT);
    signal state_mem : state_mem_t := MEM_IDLE;
    signal wait_cnt : integer range 0 to 32 := 0;
    constant DELAY  : integer := 30;

    type state_main_t is (IDLE, RECORDING, PLAYING, PLAY_FETCH);
    signal state_main : state_main_t := IDLE;

begin

    o_Msg_Status <= '1' when (max_rec_addr > 0) else '0';
    ram_ub <= '0'; ram_lb <= '0';

    -------------------------------------------------------------------------
    -- PROCESS 1: HIGH SPEED PWM GENERATOR
    -- Runs on 81MHz CLK directly to create smooth analog output
    -------------------------------------------------------------------------
    process(CLK)
    begin
        if rising_edge(CLK) then
            if state_main = PLAYING or state_main = PLAY_FETCH then
                pwm_counter <= pwm_counter + 1;
                -- Compare 8-bit counter with 8-bit audio value
                if pwm_counter < pwm_duty then
                    SPK_BIT <= '1';
                else
                    SPK_BIT <= '0';
                end if;
            else
                SPK_BIT <= '0';
                pwm_counter <= (others => '0');
            end if;
        end if;
    end process;

    -------------------------------------------------------------------------
    -- PROCESS 2: MAIN CONTROL & SAMPLING (Decimation)
    -------------------------------------------------------------------------
    process(CLK)
    begin
        if rising_edge(CLK) then
            REC_LED <= '0';
            PLAY_LED <= '0';
            reset_addr_req <= '0'; 

            case state_main is
                
                when IDLE =>
                    read_req  <= '0';
                    -- Reset PWM duty to silence (mid-point or 0)
                    pwm_duty <= (others => '0');
                    
                    if REC_BTN = '1' then
                        state_main <= RECORDING;
                        reset_addr_req <= '1'; 
                        sample_cnt <= 0;
                        pdm_accum  <= 0;
                        write_pending <= '0'; 
                    elsif PLAY_BTN = '1' then
                        state_main <= PLAY_FETCH;
                        reset_addr_req <= '1'; 
                        sample_cnt <= 0;
                    end if;

                -- ================= RECORDING (8-bit Decimation) =================
                when RECORDING =>
                    REC_LED <= '1';
                    
                    if write_ack = '1' then
                        write_pending <= '0';
                    end if;

                    if REC_BTN = '0' then
                        state_main <= IDLE;
                    elsif MIC_TICK = '1' then
                        -- Accumulate PDM bits
                        if MIC_BIT = '1' then
                            if pdm_accum < DECIMATION_MAX then
                                pdm_accum <= pdm_accum + 1;
                            end if;
                        end if;

                        -- End of sample period (256 ticks)
                        if sample_cnt = DECIMATION_MAX then
                            sample_cnt <= 0;
                            
                            -- Store 8-bit value
                            write_buffer <= std_logic_vector(to_unsigned(pdm_accum, 16));
                            write_pending <= '1'; 
                            
                            pdm_accum <= 0; 
                        else
                            sample_cnt <= sample_cnt + 1;
                        end if;
                    end if;

                -- ================= PLAYBACK (Fetch Data for PWM) =================
                when PLAY_FETCH =>
                    PLAY_LED <= '1';
                    read_req <= '1';
                    
                    if read_ready = '1' then
                        read_req <= '0';
                        -- Update the PWM duty cycle for the High Speed process
                        pwm_duty <= unsigned(read_buffer(7 downto 0));
                        
                        state_main <= PLAYING;
                        sample_cnt <= 0;
                    end if;

                when PLAYING =>
                    PLAY_LED <= '1';
                    
                    if PLAY_BTN = '0' then
                        state_main <= IDLE;
                    elsif MIC_TICK = '1' then
                        -- We use MIC_TICK only for timing the duration of the sample
                        -- The actual PWM toggling happens in Process 1
                        
                        if sample_cnt = DECIMATION_MAX then
                            sample_cnt <= 0;
                            state_main <= PLAY_FETCH; -- Fetch next sample
                        else
                            sample_cnt <= sample_cnt + 1;
                        end if;
                    end if;
            end case;
        end if;
    end process;

    ------------------------------------------------------------------------
    -- PROCESS 3: MEMORY CONTROLLER
    -------------------------------------------------------------------------
    process(CLK)
    begin
        if rising_edge(CLK) then
            -- Default Outputs
            ram_cen <= '1';
            ram_wen <= '1'; 
            ram_oen <= '1';
            read_ready <= '0';
            write_ack  <= '0';

            if reset_addr_req = '1' then
                addr_ptr <= (others => '0');
            end if;

            case state_mem is
                when MEM_IDLE =>
                    if write_pending = '1' then
                        state_mem <= MEM_WRITE_ACT;
                        write_ack <= '1'; 
                        wait_cnt <= 0;
                    elsif read_req = '1' then
                        if addr_ptr >= max_rec_addr and max_rec_addr > 0 then
                            addr_ptr <= (others => '0');
                        end if;
                        state_mem <= MEM_READ_ACT;
                        wait_cnt <= 0;
                    end if;

                when MEM_WRITE_ACT =>
                    ram_addr <= std_logic_vector(addr_ptr);
                    ram_data_o <= write_buffer;
                    ram_cen <= '0';
                    ram_wen <= '0'; 
                    state_mem <= MEM_WRITE_WAIT;

                when MEM_WRITE_WAIT =>
                    ram_addr <= std_logic_vector(addr_ptr);
                    ram_data_o <= write_buffer;
                    ram_cen <= '0';
                    ram_wen <= '0';
                    
                    if wait_cnt < DELAY then
                        wait_cnt <= wait_cnt + 1;
                    else
                        
                        addr_ptr <= addr_ptr + 2;
                        max_rec_addr <= addr_ptr + 2;
                        state_mem <= MEM_IDLE;
                    end if;

                when MEM_READ_ACT =>
                    ram_addr <= std_logic_vector(addr_ptr);
                    ram_cen <= '0';
                    ram_oen <= '0'; 
                    ram_wen <= '1'; 
                    state_mem <= MEM_READ_WAIT;

                when MEM_READ_WAIT =>
                    ram_addr <= std_logic_vector(addr_ptr);
                    ram_cen <= '0';
                    ram_oen <= '0';
                    
                    if wait_cnt < DELAY then
                        wait_cnt <= wait_cnt + 1;
                    else
                        read_buffer <= ram_data_i;
                        read_ready <= '1'; 
                        
                        
                        if read_req = '0' then
                            addr_ptr <= addr_ptr + 2;
                            state_mem <= MEM_IDLE;
                        end if;
                    end if;
            end case;
        end if;
    end process;

end architecture;