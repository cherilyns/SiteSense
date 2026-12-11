# Hardware and programming

The [final ver7 KiCad project](../hardware/kicad/ver7/README.md) contains the PCB,
schematics, and custom libraries. Build commands are in [Build and installation](BUILD.md).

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
Pin assignments match the ver7 PCB. LEDs 1-4, PWM0 and button 4 remain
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
disconnected when using P20. See [Nordic's P20 guide](https://docs.nordicsemi.com/r/bundle/ug_nrf52840_dk/page/ug/dk/ext_programming_support_p20.html).

From an nRF Connect SDK terminal:

```powershell
$probeSerial = Read-Host "Enter the intended DK J-Link serial number"
.\build_phone_demo.ps1 -Flash -ProbeSerial $probeSerial
```

The DK routes programming to the external target when it senses target power
on P20 pin 3. Confirm that wiring before flashing to avoid programming the
DK's own chip. The programmer serial identifies the DK probe, not which MCU
is selected. After flashing, look for SiteSense in the phone app and check
sensor and SD statuses. Insert a FAT-formatted SD card before boot.

## Live readings in VS Code

Install SEGGER J-Link first. The script finds `JLinkRTTLogger.exe` on PATH or
under the installed `Program Files/SEGGER/JLink*` folders. For another location,
pass `-LoggerPath` or set `SITESENSE_RTT_LOGGER`. Set `-ToolchainRoot` (or
`SITESENSE_TOOLCHAIN_ROOT`) when the SDK's `arm-zephyr-eabi-nm` is not on PATH.
`-BuildDirectory` selects an alternate firmware output folder.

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
commanded 5 V supply when the rail is OFF. Sensor and storage status fields should be checked during each new hardware setup. See [validation](VALIDATION.md) for the limits of the reported tests.



## Earlier pin map

The historical [pre-E73 pin map](../pinmap-backup-before-e73/README.md) is retained
for traceability and is not used by the active firmware build.
