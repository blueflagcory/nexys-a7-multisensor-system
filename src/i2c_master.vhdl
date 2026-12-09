LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.std_logic_unsigned.all;

ENTITY i2c_master IS
  GENERIC(
    input_clk : INTEGER := 100_000_000; -- CHANGED to 100MHz
    bus_clk   : INTEGER := 400_000);    -- 400kHz speed
  PORT(
    clk       : IN     STD_LOGIC;                    
    rst_n     : IN     STD_LOGIC;                    
    ena       : IN     STD_LOGIC;                    
    addr      : IN     STD_LOGIC_VECTOR(6 DOWNTO 0); 
    rw        : IN     STD_LOGIC;                    
    data_wr   : IN     STD_LOGIC_VECTOR(7 DOWNTO 0); 
    busy      : OUT    STD_LOGIC;                    
    data_rd   : OUT    STD_LOGIC_VECTOR(7 DOWNTO 0); 
    ack_error : BUFFER STD_LOGIC;                    
    sda       : INOUT  STD_LOGIC;                    
    scl       : INOUT  STD_LOGIC);                   
END i2c_master;

ARCHITECTURE logic OF i2c_master IS
  CONSTANT divider  :  INTEGER := (input_clk/bus_clk)/4; 
  TYPE machine IS(readystate, startstate, command, slv_ack1, write, read, slv_ack2, mstr_ack, stopstate); 
  SIGNAL state         : machine;  
  SIGNAL dataclk       : STD_LOGIC;
  SIGNAL dataclkprev   : STD_LOGIC;
  SIGNAL scl_clk       : STD_LOGIC;
  SIGNAL scl_ena       : STD_LOGIC := '0';
  SIGNAL sda_int       : STD_LOGIC := '1';
  SIGNAL sda_ena_n     : STD_LOGIC;
  SIGNAL addrrw        : STD_LOGIC_VECTOR(7 DOWNTO 0);
  SIGNAL datatx        : STD_LOGIC_VECTOR(7 DOWNTO 0);
  SIGNAL datarx        : STD_LOGIC_VECTOR(7 DOWNTO 0);
  SIGNAL bit_cnt       : INTEGER RANGE 0 TO 7 := 7;
  SIGNAL stretch       : STD_LOGIC := '0';
BEGIN
  PROCESS(clk, rst_n)
    VARIABLE count  :  INTEGER RANGE 0 TO divider*4; 
  BEGIN
    IF(rst_n = '0') THEN
      stretch <= '0';
      count := 0;
    ELSIF(clk'EVENT AND clk = '1') THEN
      dataclkprev <= dataclk;
      IF(count = divider*4-1) THEN
        count := 0;
      ELSIF(stretch = '0') THEN
        count := count + 1;
      END IF;
      CASE count IS
        WHEN 0 TO divider-1 =>
          scl_clk <= '0';
          dataclk <= '0';
        WHEN divider TO divider*2-1 =>
          scl_clk <= '0';
          dataclk  <= '1';
        WHEN divider*2 TO divider*3-1 =>
          scl_clk <= '1';
          IF(scl = '0') THEN
            stretch <= '1';
          ELSE
            stretch <= '0';
          END IF;
          dataclk  <= '1';
        WHEN OTHERS =>
          scl_clk <= '1';
          dataclk  <= '0';
      END CASE;
    END IF;
  END PROCESS;

  PROCESS(clk, rst_n)
  BEGIN
    IF(rst_n = '0') THEN
      state <= readystate;
      busy <= '1';
      scl_ena <= '0';
      sda_int <= '1';
      ack_error <= '0';
      bit_cnt <= 7;
      data_rd <= "00000000";
    ELSIF(clk'EVENT AND clk = '1') THEN
      IF(dataclk = '1' AND dataclkprev = '0') THEN
        CASE state IS
          WHEN readystate =>
            IF(ena = '1') THEN
              busy <= '1';
              addrrw <= addr & rw;
              datatx <= data_wr;
              state <= startstate;
            ELSE
              busy <= '0';
              state <= readystate;
            END IF;
          WHEN startstate =>
            busy <= '1';
            sda_int <= addrrw(bit_cnt);
            state <= command;
          WHEN command =>
            IF(bit_cnt = 0) THEN
              sda_int <= '1';
              bit_cnt <= 7;
              state <= slv_ack1;
            ELSE
              bit_cnt <= bit_cnt - 1;
              sda_int <= addrrw(bit_cnt-1);
              state <= command;
            END IF;
          WHEN slv_ack1 =>
            IF(addrrw(0) = '0') THEN
              sda_int <= datatx(bit_cnt);
              state <= write;
            ELSE
              sda_int <= '1';
              state <= read;
            END IF;
          WHEN write =>
            busy <= '1';
            IF(bit_cnt = 0) THEN
              sda_int <= '1';
              bit_cnt <= 7;
              state <= slv_ack2;
            ELSE
              bit_cnt <= bit_cnt - 1;
              sda_int <= datatx(bit_cnt-1);
              state <= write;
            END IF;
          WHEN read =>
            busy <= '1';
            IF(bit_cnt = 0) THEN
              IF(ena = '1' AND addrrw = addr & rw) THEN
                sda_int <= '0';
              ELSE
                sda_int <= '1';
              END IF;
              bit_cnt <= 7;
              data_rd <= datarx;
              state <= mstr_ack;
            ELSE
              bit_cnt <= bit_cnt - 1;
              state <= read;
            END IF;
          WHEN slv_ack2 =>
            IF(ena = '1') THEN
              busy <= '0';
              addrrw <= addr & rw;
              datatx <= data_wr;
              IF(addrrw = addr & rw) THEN
                sda_int <= data_wr(bit_cnt);
                state <= write;
              ELSE
                state <= startstate;
              END IF;
            ELSE
              state <= stopstate;
            END IF;
          WHEN mstr_ack =>
            IF(ena = '1') THEN
              busy <= '0';
              addrrw <= addr & rw;
              datatx <= data_wr;
              IF(addrrw = addr & rw) THEN
                sda_int <= '1';
                state <= read;
              ELSE
                state <= startstate;
              END IF;
            ELSE
              state <= stopstate;
            END IF;
          WHEN stopstate =>
            busy <= '0';
            state <= readystate;
        END CASE;
      ELSIF(dataclk = '0' AND dataclkprev = '1') THEN
        CASE state IS
          WHEN startstate =>
            IF(scl_ena = '0') THEN
              scl_ena <= '1';
              ack_error <= '0';
            END IF;
          WHEN slv_ack1 =>
            IF(sda /= '0' OR ack_error = '1') THEN
              ack_error <= '1';
            END IF;
          WHEN read =>
            datarx(bit_cnt) <= sda;
          WHEN slv_ack2 =>
            IF(sda /= '0' OR ack_error = '1') THEN
              ack_error <= '1';
            END IF;
          WHEN stopstate =>
            scl_ena <= '0';
          WHEN OTHERS =>
            NULL;
        END CASE;
      END IF;
    END IF;
  END PROCESS;

  WITH state SELECT
    sda_ena_n <= dataclkprev WHEN startstate,
                 NOT dataclkprev WHEN stopstate,
                 sda_int WHEN OTHERS;

  scl <= '0' WHEN (scl_ena = '1' AND scl_clk = '0') ELSE 'Z';
  sda <= '0' WHEN sda_ena_n = '0' ELSE 'Z';
  
END logic;