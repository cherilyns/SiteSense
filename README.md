# Renewable node

## Bluetooth phone demonstration

BLE support is now included. Follow [PHONE_SETUP.md](PHONE_SETUP.md) to build,
flash the nRF52840 DK and view all existing measurements and sensor/SD statuses
in nRF Connect for Mobile. The device advertises as `SiteSense`; its 16 measurement text
characteristics support Read and Notify. Sampling and microSD logging continue
without a connected phone. Use `build_phone_demo.ps1 -Flash` for the new
`build_ble` configuration. Phone/hardware acceptance remains to be performed.

Integrated nRF52840 DK application using the real Modbus irradiance reader from
`blinky`, the DS18B20 reader from `Temperature_sensor`, and the FAT SD storage
backend from `SD_card_nRF`. Original projects are unchanged.

## Wiring

| Device signal | DK pin |
| --- | --- |
| Solar RS485 adapter TX input | P0.26 (UART1 TX) |
| Solar RS485 adapter RX output | P0.08 (UART1 RX) |
| RS485 DE / active-low RE tied together | P0.24 (high to transmit) |
| Anemometer red (passive reed switch) | P0.04 |
| Anemometer black | GND |
| DS18B20 data | P0.03 |
| SD SCK | P0.13 |
| SD MOSI | P0.15 |
| SD MISO | P0.20 |
| SD CS | P0.22 |
| SD card detect (active low) | P0.17 |
| Battery voltage / AIN4 | P0.28 |
| Solar panel voltage / AIN5 | P0.29 |
| 5 V regulator enable (active high) | P1.02 |

Use common ground and the appropriate supply for each sensor. The DK GPIOs need
3.3 V compatible signals; the solar sensor connects through the RS485 adapter.
Use the DS18B20's external data pull-up (typically 4.7 kohm to 3.3 V) and powered
three-wire operation. Solar settings are unchanged: 4800 baud, address 1,
function 03, register 0, one register, interpreted as W/m2.

SD uses SPI2 because SPI1 and UART1 share an nRF52840 hardware peripheral.
Pin assignments now match SiteSense_E73. LEDs 1-4, PWM0 and button 4 remain
disabled. UART0 console is TX-only on P0.06 so it does not claim P0.08, now
used by UART1 RX. Console keyboard input is unavailable.

**DK hardware test:** P0.08 is physically connected to the onboard debugger's
VCOM transmitter. Isolate that connection before driving P0.08 from the RS485
adapter; changing pinctrl does not remove a physical connection. Keep P0.06
connected to the debugger receiver for serial log output. Consult the hardware
documentation for your exact DK revision before changing bridges.

Pin assignments were checked against both the ver4 schematic netlist and PCB
U4 footprint. SD card detect is now passed to the SPI SDHC driver. Insert the
card before boot; live removal/reinsertion and automatic remount are not implemented.
On a DK, also wire P0.17 to the socket detect switch (or ground it for a breakout
without one), because an open detect input reports no card.

The three new signals are implemented in `src/power_monitor.c`. P1.02 is driven
high at startup and kept high, with 100 ms settling before sensor initialization.
Battery and solar use 12-bit SAADC with internal 0.6 V reference, gain 1/6,
40 us acquisition, offset calibration and 16x oversampling. Conversion uses:

- Battery mV = ADC input mV * (150000 + 100000) / 100000.
- Solar mV = ADC input mV * (270000 + 30100) / 30100.

The app displays source voltages in V, with independent error statuses, history
plots and CSV export. Irradiance is still a separate Modbus measurement.
New BLE IDs 14/15 are solar/battery voltage; 16/17 are their statuses. ID 13
remains the history/clock endpoint. Update firmware and phone app together.

New records go to `POWER.CSV`, which includes four appended voltage/status
columns. Existing `HISTORY.CSV` remains on the card, but the history endpoint now
serves `POWER.CSV`. The phone parser supports both old 11-column and new 15-column
records. Failed ADC measurements are blank in CSV and INVALID over BLE.

Other MCU application nets (temperature P0.03, wind P0.04, RS485 P0.08/P0.24/P0.26)
already match the PCB. P1.00/SWO and SWD are debugger signals; no sensor driver is
needed. P0.18 is reset, and P0.00/P0.01 are the low-frequency crystal pins.
No further connected application GPIO was found in the ver4 netlist. This checks
net assignments, not PCB routing, component assembly, or electrical operation.
The build still targets the nRF52840 DK; E73 clock, reset and regulator board
configuration must be verified on the assembled board. UART console P0.06 is
unconnected on this PCB, so a serial terminal will not receive it without a wire.

## Build and run

Use an nRF Connect SDK v3.4.1 terminal (or add this folder as an application in
nRF Connect for VS Code):

```powershell
west build -b nrf52840dk/nrf52840 . -d build
west flash -d build
```

Insert a FAT-formatted SD card before boot. The application never formats it.
Console output uses the board's normal UART0 console.

## Logged data

Sample every 10 seconds while connected, otherwise every 60 seconds. Append
the latest sample every 60 seconds to `/SD:/POWER.CSV`. A new file gets this header:

```csv
uptime_ms,solar_irradiance_wm2,temperature_c,solar_status,temperature_status,wind_pulses,wind_window_ms,wind_frequency_hz,wind_speed_m_s,wind_status,solar_voltage_v,battery_voltage_v,solar_voltage_status,battery_voltage_status
```

`uptime_ms` is the start of the sampling cycle in milliseconds since boot, not
calendar/Unix time; it restarts at each reboot. Temperature retains six decimal
places, including negative values. Status 0 means a successful reading. A failed
sensor has a blank value and a negative Zephyr errno status; the other sensor is
still logged. Firmware writes measured values only.

Solar reception checks response length, address, function, byte count, and CRC.
If UART buffer release times out, solar acquisition stops until reboot to prevent
unsafe buffer reuse; temperature logging continues. Other solar errors are
retried next cycle. SD initialization is retried after failure; failed writes are
reported on the console. There is no RAM backlog, so samples during SD failures
are lost. Each successful append is synced and closed. Stop power only after a
write completes; removing media during writing can still corrupt a FAT card.

## Reed-switch anemometer

P0.04 uses its internal pull-up; the passive switch closes to GND. No supply wire
is needed. Falling-edge interrupts count closures, rejecting pulses less than
5 ms after the last accepted pulse. This debounce setting must be checked against
the sensor's maximum pulse rate and bounce characteristics.

Each sample snapshots and resets the count with interrupts locked. Frequency is
calculated using the actual elapsed window, including the shorter first window.
Zero pulses is valid and cannot distinguish calm wind from a disconnected cable.
Wind speed (m/s) = frequency (Hz) * 2/3, using SparkFun's 2.4 km/h per closure/second.
Speed is rounded to 0.001 m/s and averaged over the actual counting window.
WINDSPD.CSV preserves previous WINDLOG.CSV and SENSORS.CSV files.

Hardware check: rotate the cups and confirm wind_pulses and wind_mHz rise; stop
and confirm they return to zero after a full measurement window. Confirm pulses
against a known rotation count and the sensor's pulses-per-revolution specification.

## Validation

The host CSV test covers header creation, append failures, missing sensor values,
64-bit uptime, and negative temperatures (including values between -1 and 0 C):

```powershell
gcc -std=c99 -Wall -Wextra -Werror -Iinclude src/sd_logger.c tests/logger_test.c -o build/logger_test.exe
./build/logger_test.exe
```

Hardware acceptance: connect both sensors and the SD card, flash the firmware,
then verify that new CSV rows appear about every 10 seconds. Disconnect one
sensor and confirm its value is blank with a nonzero status while the other
continues logging. Reboot and confirm existing rows are retained. This project
has not yet been tested against connected hardware.

The previous pin definitions are backed up in `pinmap-backup-before-e73/`.
