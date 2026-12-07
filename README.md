# SiteSense

SiteSense is a portable, solar-assisted monitoring node for preliminary wind
and solar resource assessment. It measures wind speed, solar irradiance,
temperature, battery voltage, and solar-panel voltage. An nRF52840 controller
saves measurements to microSD, and a Flutter phone app shows live readings and
downloads history over Bluetooth without internet access.

## Project goals

- Record local weather and electrical measurements over time.
- Support outdoor monitoring using a rechargeable battery and solar charging.
- Keep recording without a phone or internet connection.
- Let users view charts and export CSV data for an initial site assessment.

This is a course prototype. Data supports preliminary assessment; it has not
been certified for investment decisions, safety-critical use, or unattended
commercial deployment. Hardware acceptance and measurement accuracy still
depend on the final assembly and test conditions.

## Start here

- [DK-to-PCB programming connections](#flash-the-ver7-pcb-through-the-dk)
- [Hourly SD files and history downloads](HOURLY_HISTORY.md)
- [Phone app setup](sitesense_mobile/README.md)
- [Clock setup](TIME_SETUP.md)
- [Licensing and third-party notices](LICENSING.md)


For actual date/time logging and setting the clock from your phone after each
startup, see [TIME_SETUP.md](TIME_SETUP.md). CSV rows include `unix_ms` before
`uptime_ms`; SD file modification times now use this synchronized UTC clock.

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

| Device signal | MCU GPIO (ver7 PCB) |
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
| SD detect (active low) | P0.17; bypassed in the current test overlay |

Use common ground and the appropriate supply for each sensor. The DK GPIOs need
3.3 V compatible signals; the solar sensor connects through the RS485 adapter.
Use the DS18B20's external data pull-up (typically 4.7 kohm to 3.3 V) and powered
three-wire operation. Solar settings are unchanged: 4800 baud, address 1,
function 03, register 0, one register, interpreted as W/m2.

SD uses SPI2 because SPI1 and UART1 share an nRF52840 hardware peripheral.
Pin assignments now match SiteSense_E73. LEDs 1-4, PWM0 and button 4 remain
disabled. The current build uses RTT instead of a UART console, leaving P0.08
available for UART1 RX. Console keyboard input is unavailable.

**DK hardware test:** P0.08 is physically connected to the onboard debugger's
VCOM transmitter. Isolate that connection before driving P0.08 from the RS485
adapter; changing pinctrl does not remove a physical connection. Keep P0.06
connected to the debugger receiver for serial log output. Consult the hardware
documentation for your exact DK revision before changing bridges.

Ver7 PCB wiring uses SD P0.13/P0.15/P0.20/P0.22 (SCK/MOSI/MISO/CS),
with card detect on P0.17. Anemometer is P0.04, battery ADC is P0.28/AIN4,
solar ADC is P0.29/AIN5, and 5 V enable is P1.02. A valid solar voltage
at or above 10 V sets P1.02 high; at or below 2 V sets it low. Otherwise it
keeps its previous state. Control updates every sample.

ADC uses 12-bit SAADC, internal 0.6 V reference with gain 1/6, 40 us acquisition,
and 16x oversampling. Source voltages use the PCB dividers:

- Battery: ADC voltage * (150k + 100k) / 100k = ADC voltage * 2.5.
- Solar: ADC voltage * (270k + 30.1k) / 30.1k.

The app shows both source voltages in V, with individual error statuses and
history charts/export. Update firmware and app together. BLE IDs 14/15 carry
solar/battery V, 16/17 their statuses; ID 13 remains history/clock. New SD data
uses one Hxxxxxxx.CSV file per UTC hour, with UNDATED.CSV for records made
before clock synchronization. Older CSV files remain on the card; the app
requests only the hourly files needed for the selected time range. The app parser can
also parse the legacy 11-column format. ADC failures give INVALID over BLE
and blank voltage cells with a nonzero status in CSV.

The current app.overlay bypasses card detect for testing and assumes a card is
present. Restore cd-gpios after verifying the socket switch.

Pin assignments were checked against the ver7 schematic netlist and SD PCB pads.
The build uses the nRF52840 DK board definition with app.overlay for the E73
module. The external 32.768 kHz crystal must be populated. Console output
uses SEGGER RTT through SWD; the UART console is disabled.

## Flash the ver7 PCB through the DK

These are the DK-to-PCB connections verified during this project. For the
nRF52840 DK (PCA10056), use the **P20 debug output** and the PCB **J10** header.
Wire by the printed signal names and pin numbers, not connector position alone:

| PCB J10 | DK connection |
| --- | --- |
| 1 SWDCLK | P20 pin 5 |
| 2 SWDIO | P20 pin 4 |
| 3 +3V3 | P20 pin 3, target voltage sense |
| 4 GND | DK header pin marked GND (common ground) |
| 5 nRESET | P20 pin 7 |
| 6 SWO | P20 pin 6 (optional) |

J10 is a custom six-pin header; do not connect a ten-pin cable directly.
Use a DK pin labeled GND for the ground wire; P20 pin 8 is not connected.
SWO is optional and is not needed for SWD programming or RTT console output.
Power the PCB and match the debugger logic voltage to the target supply using
the guide for your exact DK revision. P20 pin 3 senses target power; it does
not supply the PCB. Avoid connecting two power supplies together. Leave P19
disconnected when using P20. See Nordic's P20 guide:
https://docs.nordicsemi.com/r/bundle/ug_nrf52840_dk/page/ug/dk/ext_programming_support_p20.html

From an nRF Connect SDK terminal:

~~~~powershell
cd C:\path\to\SiteSense
.\build_phone_demo.ps1
$probeSerial = Read-Host "Enter your DK J-Link serial number"
west flash -d build_ble --runner jlink --dev-id $probeSerial
~~~~

The DK routes programming to the external target when it senses target power
on P20 pin 3. Confirm that wiring before flashing to avoid programming the
DK's own chip. The programmer serial identifies the DK probe, not which MCU
is selected. After flashing, look for SiteSense in the phone app and check
sensor and SD statuses. Insert a FAT-formatted SD card before boot.

## Build and run

Use an nRF Connect SDK v3.4.1 terminal (or add this folder as an application in
nRF Connect for VS Code):

```powershell
west build -b nrf52840dk/nrf52840 . -d build
west flash -d build
```

Insert a FAT-formatted SD card before boot. The application never formats it.
Console output uses SEGGER RTT through the DK SWD connection.

## Logged data

Sample every 10 seconds while connected, otherwise every 60 seconds. Append
the latest sample every 60 seconds to `/SD:/Hxxxxxxx.CSV`, where xxxxxxx is
the UTC Unix epoch hour padded to seven digits. Before clock synchronization,
records go to `/SD:/UNDATED.CSV`. Each new file gets this header:

```csv
unix_ms,uptime_ms,solar_irradiance_wm2,temperature_c,solar_status,temperature_status,wind_pulses,wind_window_ms,wind_frequency_hz,wind_speed_m_s,wind_status,solar_voltage_v,battery_voltage_v,solar_voltage_status,battery_voltage_status
```

`unix_ms` is the UTC timestamp at the start of the sampling cycle, or zero until
the phone sets the clock after startup. `uptime_ms` is the start of the sampling
cycle in milliseconds since boot, not
calendar/Unix time; it restarts at each reboot. Temperature retains six decimal
places, including negative values. Status 0 means a successful reading. A failed
sensor has a blank value and a negative Zephyr errno status; the other sensor is
still logged. Firmware logs real sensor values only.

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
Hourly logging leaves older POWER.CSV, HISTORY.CSV, WINDSPD.CSV and WINDLOG.CSV files unchanged.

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
then verify that new CSV rows appear about every 60 seconds. Disconnect one
sensor and confirm its value is blank with a nonzero status while the other
continues logging. Reboot and confirm existing rows are retained. This project
requires hardware acceptance for each firmware and PCB revision. Automated
tests alone do not verify sensor accuracy or physical Bluetooth transfers.

The previous pin definitions are backed up in `pinmap-backup-before-e73/`.

## Live readings in VS Code

Keep the PCB powered and SWD connected. From the project directory in a
PowerShell terminal, run `.\view_readings.ps1`.
With multiple probes, use `.\view_readings.ps1 -ProbeSerial YOUR_PROBE_SERIAL`
or set `SITESENSE_PROBE_SERIAL` in your local environment. The script uses the installed SEGGER RTT logger and follows its output. Close
other RTT/debug sessions before starting a new logger. If a logger is already
running for this project, the script follows the existing log.

If PowerShell blocks scripts and the logger is already running, use:

```powershell
Get-Content .\build_ble\readings-rtt.log -Tail 30 -Wait
```

Press Ctrl+C to stop viewing. Sampling is every 10 seconds with an active BLE
connection, otherwise every 60 seconds. SD writes remain scheduled every 60 seconds.
Output includes temperature, irradiance, wind, battery voltage, solar voltage,
and the sensor 5 V enable command. ON/OFF describes the GPIO command, not a
measurement of the output rail. Sensor and SD errors remain visible.

The existing solar rail control starts OFF, enables at solar voltage >=10 V,
and disables at <=2 V. The irradiance sensor powered from J6 therefore has no
commanded 5 V supply when the rail is OFF. Earlier bench logs showed SD mounting
and irradiance errors and intermittent
temperature errors. Recheck these on the current hardware before deployment.


## Prototype security and privacy

BLE currently does not require pairing, authentication, or encryption for its
GATT reads and writes. A nearby person with a compatible BLE tool can connect,
read measurements/history, and set the node clock. Use the prototype in a
controlled setting. Access control and authenticated clock writes are needed
before deployments where confidentiality or data integrity matters.

The app has no application analytics or cloud-upload feature. CSV sharing is
started by the user and includes recording times and a device identifier.
Review exports before sharing them. Downloaded history is kept in memory and
cleared on disconnection; files exported to other apps are managed by those apps.

Current documentation uses example paths and probe identifiers. Older Git
commits still contain contributor names, email addresses, local paths, and a
debugger serial number. Updating current files does not erase that history.

## Licensing

Original project rights remain with the respective authors; no general reuse
license has been granted. Third-party components keep their own licenses.
See [LICENSING.md](LICENSING.md) and
[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt). In the phone app, tap the
information icon for open-source licenses. The SiteSense icon is original
project artwork rather than the Flutter logo.

## AI assistance and publication

OpenAI ChatGPT/Codex assisted with firmware and mobile-app code, debugging,
documentation, and the SiteSense icon. The team is responsible for reviewing
the work, understanding it, and testing the hardware. AI-generated output is
not evidence that a feature has been validated.

The [EECS 473 project policy](https://www.eecs.umich.edu/courses/eecs473/overview.html)
permits project AI assistance when disclosed in the final report. It also
limits AI tools to $30/month unless the instructor approves an exception.
Before public release, confirm permission for
any other contributors' work and any applicable sponsor restrictions.

## Acknowledgements

We thank Infineon, Dr. Mark Brehob, James Carl, and GSIs Alec Zettel,
Frederick (Yihang) Yin, and Sam Desai for their support, guidance, and feedback.
We also acknowledge the maintainers of Nordic nRF Connect SDK, Zephyr,
Flutter, and the open-source libraries listed in the third-party notices.
Acknowledgement does not imply endorsement or transfer of ownership.
