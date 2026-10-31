# Renewable node

## Bluetooth phone demonstration

BLE support is now included. Follow [PHONE_SETUP.md](PHONE_SETUP.md) to build,
flash the nRF52840 DK and view all existing measurements and sensor/SD statuses
in nRF Connect for Mobile. The device advertises as `SiteSense`; its 11 text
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
| SD SCK | P0.28 (DK A2) |
| SD MOSI | P0.29 (DK A3) |
| SD MISO | P0.30 (DK A4) |
| SD CS | P0.31 (DK A5) |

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

Solar direction remains P0.24, receiver output P0.08, and UART TX P0.26.
For the current SD pin test, connect SCK to P0.28 (A2), MOSI to P0.29 (A3),
MISO to P0.30 (A4), and CS to P0.31 (A5). All four SD signals moved from
P1.00/P1.02/P0.20/P0.22. I2C1 is disabled so it does not claim P0.30/P0.31.
These connections target the nRF52840 DK; confirm pin availability before using
an E73 module. Connect power according to the SD breakout's specifications.
The schematic's P0.17 card-detect input is not used by this application; insert
the card before boot as before. This remains a DK build configuration; a final
E73 build also needs its board, clock and regulator settings verified.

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
`/SD:/WINDSPD.CSV`. A new file gets this header:

```csv
uptime_ms,solar_irradiance_wm2,temperature_c,solar_status,temperature_status,wind_pulses,wind_window_ms,wind_frequency_hz,wind_speed_m_s,wind_status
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
