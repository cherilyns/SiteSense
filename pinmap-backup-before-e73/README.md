# Renewable node

Integrated nRF52840 DK application using the real Modbus irradiance reader from
`blinky`, the DS18B20 reader from `Temperature_sensor`, and the FAT SD storage
backend from `SD_card_nRF`. Original projects are unchanged.

## Wiring

| Device signal | DK pin |
| --- | --- |
| Solar RS485 adapter TX input | P0.26 (UART1 TX) |
| Solar RS485 adapter RX output | P0.27 (UART1 RX) |
| RS485 DE / active-low RE tied together | P0.25 (high to transmit) |
| Anemometer red (passive reed switch) | P0.04 |
| Anemometer black | GND |
| DS18B20 data | P0.03 |
| SD SCK | P0.13 |
| SD MOSI | P0.15 |
| SD MISO | P0.14 |
| SD CS | P0.16 |

Use common ground and the appropriate supply for each sensor. The DK GPIOs need
3.3 V compatible signals; the solar sensor connects through the RS485 adapter.
Use the DS18B20's external data pull-up (typically 4.7 kohm to 3.3 V) and powered
three-wire operation. Solar settings are unchanged: 4800 baud, address 1,
function 03, register 0, one register, interpreted as W/m2.

SD uses SPI2 because SPI1 and UART1 share an nRF52840 hardware peripheral.
Pin assignments match the existing projects. LEDs 1–4, PWM0, and button 4 are
disabled in the overlay because those pins are assigned to SPI and RS485 control.
Do not press button 4 while using RS485 direction control on P0.25.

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

Every 10 seconds, read irradiance and temperature sequentially, then append to
`/SD:/WINDLOG.CSV`. A new file gets this header:

```csv
uptime_ms,solar_irradiance_wm2,temperature_c,solar_status,temperature_status,wind_pulses,wind_window_ms,wind_frequency_hz,wind_status
```

`uptime_ms` is the start of the sampling cycle in milliseconds since boot, not
calendar/Unix time; it restarts at each reboot. Temperature retains six decimal
places, including negative values. Status 0 means a successful reading. A failed
sensor has a blank value and a negative Zephyr errno status; the other sensor is
still logged. No simulated wind, voltage, or sensor values are written.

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
No wind speed is reported until the manufacturer's calibration is known.
WINDLOG.CSV preserves the previous SENSORS.CSV file and schema.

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
