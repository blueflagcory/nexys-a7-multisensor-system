library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity xadc_handler is
    Port ( 
        CLK100MHZ   : in  STD_LOGIC;
        vauxp3      : in  STD_LOGIC;
        vauxn3      : in  STD_LOGIC;
        voltage_raw : out STD_LOGIC_VECTOR (11 downto 0); -- Output 12-bit raw data
        drdy        : out STD_LOGIC
    );
end xadc_handler;

architecture Behavioral of xadc_handler is

    -- Component Declaration for the XADC Wizard IP
    component xadc_wiz_0
    port (
        daddr_in    : in  STD_LOGIC_VECTOR (6 downto 0);
        den_in      : in  STD_LOGIC;
        di_in       : in  STD_LOGIC_VECTOR (15 downto 0);
        dwe_in      : in  STD_LOGIC;
        do_out      : out STD_LOGIC_VECTOR (15 downto 0);
        drdy_out    : out STD_LOGIC;
        dclk_in     : in  STD_LOGIC;
        vauxp3      : in  STD_LOGIC;
        vauxn3      : in  STD_LOGIC;
        busy_out    : out STD_LOGIC;
        channel_out : out STD_LOGIC_VECTOR (4 downto 0);
        eoc_out     : out STD_LOGIC;
        eos_out     : out STD_LOGIC;
        alarm_out   : out STD_LOGIC;
        vp_in       : in  STD_LOGIC;
        vn_in       : in  STD_LOGIC
    );
    end component;

    signal eoc_out      : std_logic;
    signal adc_data_full: std_logic_vector(15 downto 0);

begin

    -- Extract the top 12 bits (MSB aligned)
    voltage_raw <= adc_data_full(15 downto 4);

    inst_xadc : xadc_wiz_0
    port map (
        daddr_in    => "0010011",   -- Address for VAUX3 (0x13)
        den_in      => eoc_out,     -- Enable read immediately after conversion ends
        di_in       => (others => '0'),
        dwe_in      => '0',
        do_out      => adc_data_full,
        drdy_out    => drdy,
        dclk_in     => CLK100MHZ,
        vauxp3      => vauxp3,
        vauxn3      => vauxn3,
        busy_out    => open,
        channel_out => open,
        eoc_out     => eoc_out,     -- End of Conversion used as triggers
        eos_out     => open,
        alarm_out   => open,
        vp_in       => '0',
        vn_in       => '0'
    );

end Behavioral;