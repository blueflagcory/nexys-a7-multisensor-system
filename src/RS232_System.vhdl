library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity RS232_System is
    Port (
        CLK             : in  STD_LOGIC;
        -- Physical Pins
        RX_Serial_In    : in  STD_LOGIC;
        TX_Serial_Out   : out STD_LOGIC;
        
        -- System Data Inputs
        i_Real_Temp     : in signed(15 downto 0);
        i_Set_Temp      : in signed(15 downto 0);
        i_RF_Val        : in std_logic_vector(7 downto 0);
        i_Alarm_Active  : in std_logic;
        i_Msg_Status    : in std_logic;

        -- Voltage input
        i_Voltage_mV    : in std_logic_vector(11 downto 0);
        
        -- Debug Output
        o_TX_Active_LED : out std_logic
    );
end RS232_System;

architecture Behavioral of RS232_System is

    -- Internal Signals
    signal w_rx_dv          : std_logic;
    signal w_rx_byte        : std_logic_vector(7 downto 0);
    signal w_tx_dv          : std_logic;
    signal w_tx_byte        : std_logic_vector(7 downto 0);
    signal w_tx_active      : std_logic;
    signal w_tx_done        : std_logic;

    -- Component Declarations
    component UART_RX is
        generic (g_CLKS_PER_BIT : integer := 10416);
        port (
            i_Clk : in std_logic; 
            i_RX_Serial : in std_logic; 
            o_RX_DV : out std_logic; 
            o_RX_Byte : out std_logic_vector(7 downto 0));
    end component;

    component UART_TX is
        generic (g_CLKS_PER_BIT : integer := 10416);
        port (
            i_Clk : in std_logic; 
            i_TX_DV : in std_logic; 
            i_TX_Byte : in std_logic_vector(7 downto 0); 
            o_TX_Active : out std_logic; 
            o_TX_Serial : out std_logic; 
            o_TX_Done : out std_logic);
    end component;

    component UART_Command_Controller is
        Port (
            CLK, RX_DV : in STD_LOGIC;
            RX_Byte : in STD_LOGIC_VECTOR (7 downto 0);
            TX_Active, TX_Done : in STD_LOGIC;
            TX_DV : out STD_LOGIC;
            TX_Byte : out STD_LOGIC_VECTOR (7 downto 0);
    
            i_Real_Temp, i_Set_Temp : in signed(15 downto 0);
            i_RF_Val : in std_logic_vector(7 downto 0);
            i_Alarm_Active, i_Msg_Status : in std_logic;
            i_Voltage_mV : in std_logic_vector(11 downto 0)
        );
    end component;

begin

    o_TX_Active_LED <= w_tx_active;

    -- 1. Receiver
    inst_rx : UART_RX
    generic map (g_CLKS_PER_BIT => 10416)
    port map (
        i_Clk       => CLK,
        i_RX_Serial => RX_Serial_In,
        o_RX_DV     => w_rx_dv,
        o_RX_Byte   => w_rx_byte
    );

    -- 2. Command Controller
    inst_ctrl : UART_Command_Controller
    port map (
        CLK             => CLK,
        RX_DV           => w_rx_dv,
        RX_Byte         => w_rx_byte,
        TX_Active       => w_tx_active,
        TX_Done         => w_tx_done,
        TX_DV           => w_tx_dv,
        TX_Byte         => w_tx_byte,
        i_Real_Temp     => i_Real_Temp,
        i_Set_Temp      => i_Set_Temp,
        i_RF_Val        => i_RF_Val,
        i_Alarm_Active  => i_Alarm_Active,
        i_Msg_Status    => i_Msg_Status,
        i_Voltage_mV    => i_Voltage_mV -- Connect signal
    );

    -- 3. Transmitter
    inst_tx : UART_TX
    generic map (g_CLKS_PER_BIT => 10416)
    port map (
        i_Clk       => CLK,
        i_TX_DV     => w_tx_dv,
        i_TX_Byte   => w_tx_byte,
        o_TX_Active => w_tx_active,
        o_TX_Serial => TX_Serial_Out,
        o_TX_Done   => w_tx_done
    );

end Behavioral;