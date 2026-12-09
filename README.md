# Multi-Sensor Embedded System on Nexys A7 (VHDL)

A single **Artix-7 (Nexys A7-100T)** design that combines voice recording and playback, temperature monitoring with an alarm, motion detection, a voltmeter, wireless 433 MHz transmission and a UART command interface. Everything is written in VHDL at register-transfer level, with no soft CPU.

Group project in *Digital Project Laboratory* (EDA234, grade 5/5) at Chalmers University of Technology, 2025.
Team: Haojie Lou, Patrik Lindström, Hujia Jia, Lanqi Zhang.

## Features

| Subsystem | Interface | Notes |
|-----------|-----------|-------|
| Audio record / playback | PDM microphone → DDR2 (MIG) → PWM speaker | 8-bit PCM at ~4.9 kHz after decimation by 256 |
| Temperature + alarm | I²C (ADT7420) | Alarm when the temperature exceeds the encoder-set threshold |
| **Motion detection** | **SPI (ADXL362)** | Bit-banged SPI master; triggers an alert on sudden acceleration change |
| **Voltmeter** | **XADC (VAUX3)** | 12-bit reading, reported over UART |
| User input | Pmod rotary encoder | **Quadrature decoding**; one mode sets the alarm threshold, the other the RF value |
| Wireless link | 433 MHz RF transmitter | Custom serial frame at 1 kbit/s |
| PC interface | RS-232 / UART | Status read-out and commands |
| Display | 8-digit 7-segment + LEDs | Time-multiplexed |

## My contributions (Lanqi Zhang)

- **Motion detector (`src/accel_driver.vhdl`).** A SPI state machine wakes the ADXL362 (writes 0x02 to POWER_CTL 0x2D) and then keeps reading the X-axis register. A sample-to-sample difference above the threshold raises `MOTION_TRIG`, which a pulse stretcher holds long enough to see on an LED.
- **Voltmeter (`src/xadc_handler.vhdl`).** The XADC Wizard DRP reads VAUX3 (address 0x13) on every end-of-conversion.
- **Rotary encoder (`src/pmod_encoder.vhdl`).** I worked on the quadrature decoding: a 2-flop synchroniser, debouncing on each channel, and direction taken from channel B on each rising edge of A.
- **Debugging on hardware:**
  - **DDR2 "double-triggering".** Playback ran at about twice the recorded pitch. The cause was that the read request stayed high for several 81 MHz memory-clock cycles, so one sample request turned into several reads and the address pointer skipped ahead. I fixed it with a blocking handshake in the memory FSM, which only returns to idle after the request is released, and by aligning the address increment to the 16-bit SDRAM word size.
  - **XADC offset.** A 0.5 V input read as about 0.4 V. The fixes were to tie the floating VAUXN input to ground, correct the channel/pin mapping, and scale against the board's 1.25 V reference.

The other modules were written by teammates: the audio/SDRAM recorder, the UART command protocol and the temperature sensor (Haojie Lou, the sensor together with Patrik Lindström); top-level integration, the RF link and the 7-segment display (Patrik Lindström); and the RS-232 module with its FT232RL PCB (Hujia Jia). The DDR2 bridge `Ram2Ddr.vhdl` is based on Digilent's Nexys reference component.

## Repository layout

```
src/          VHDL sources (top.vhdl is the top level)
ip/           Vivado IP configurations (.xci): clock wizard, MIG DDR2, BRAM, XADC
constraints/  Nexys-A7-100T.xdc
```

## Rebuilding

1. Create a Vivado project for the `xc7a100tcsg324-1` part.
2. Add `src/*.vhdl` and `constraints/Nexys-A7-100T.xdc`.
3. Add the `.xci` files from `ip/` and choose *Upgrade/Generate Output Products*.
4. Set `top` as the top module, then synthesise, implement and program the board.

## Skills shown

VHDL RTL design · SPI / I²C / UART protocols · XADC · DDR2 via MIG · clock-domain handshakes · debugging on real hardware
