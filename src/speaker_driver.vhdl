library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity speaker_driver is
    port (
        AUDIO_IN : in  std_logic;
        ENABLE   : in  std_logic;
        AUD_PWM  : out std_logic;
        AUD_SD   : out std_logic
    );
end entity;

architecture rtl of speaker_driver is
begin
    AUD_SD  <= ENABLE;
    AUD_PWM <= AUDIO_IN when (ENABLE = '1') else '0';
end architecture;