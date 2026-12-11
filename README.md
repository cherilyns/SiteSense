# SiteSense

Portable wind and solar monitoring with local storage and an offline Bluetooth dashboard.

![SiteSense assembled prototype](docs/images/station.png)

SiteSense measures wind speed, solar irradiance, temperature, battery voltage,
and solar-panel voltage. An nRF52840 controller records measurements to microSD.
The Flutter phone app displays live values, downloads selected hours of history,
and exports CSV without requiring an internet connection during use.

Developed for EECS 473, Fall 2026, at the University of Michigan.

## Features

- Solar-assisted battery power and a custom revision-7 PCB.
- Reed-switch anemometer, DS18B20 temperature, and RS-485 irradiance sensing.
- Independent sensor-status fields so failed readings remain distinguishable.
- Hourly CSV files, with one recorded sample approximately every minute.
- Live Bluetooth readings, date-range history downloads, and CSV export.
- ASA enclosure, adjustable panel brackets, and a removable sensor mast.

The outdoor test recorded 1,903 rows over approximately 32 hours. See
[validation and limitations](docs/VALIDATION.md) for valid-reading counts,
test conditions, and the distinction between logging and sensor accuracy.
This is a course prototype; long-term energy balance and a formal weather rating
have not been established.

## Start here

| Task | Guide |
| --- | --- |
| Build firmware or install the Android app | [Build and installation](docs/BUILD.md) |
| Wire or program the custom PCB | [Hardware and programming](docs/HARDWARE.md) |
| Open the final PCB and schematics | [KiCad revision 7](hardware/kicad/ver7/README.md) |
| Use the phone app or browser demo | [Mobile app](sitesense_mobile/README.md) |
| Inspect the BLE service with nRF Connect | [BLE diagnostic guide](PHONE_SETUP.md) |
| Understand records and status fields | [Data format](docs/DATA_FORMAT.md) |
| Synchronize time after restarting | [Clock setup](TIME_SETUP.md) |
| Download or convert recorded history | [Hourly history](HOURLY_HISTORY.md) |
| Review tests and known limits | [Validation](docs/VALIDATION.md) |

## System architecture

![SiteSense interfaces and power flow](docs/images/architecture.png)

The MCU communicates with sensors through GPIO, 1-Wire, UART/RS-485, and ADC.
SPI connects the microSD card, and the MCU's integrated BLE radio connects the
phone. A solar panel supplements the rechargeable battery through the charging
circuit. Firmware switches the irradiance sensor supply using panel-voltage
hysteresis.

## Repository layout

```text
include/                 Firmware interfaces
src/                     Firmware implementation
sitesense_mobile/        Flutter app and tests
hardware/kicad/ver7/     Final KiCad source and custom libraries
docs/                    Build, hardware, data, and validation guides
tests/                   Host-side logger and conversion tests
tools/                   CSV conversion and documentation checks
.github/workflows/       Automated source checks
codemagic.yaml           Optional unsigned iOS cloud-build configuration
```

## Development checks

The [Project checks workflow](.github/workflows/checks.yml) runs the host C logger
test, Python conversion tests, documentation-link checks, Flutter analysis and
tests, and a web build. The app tests include a bundled synthetic CSV fixture;
they do not require a private dataset. See [local commands](docs/BUILD.md#local-checks).

Native Android compilation, physical BLE transfers, sensor accuracy, and hardware
acceptance are separate checks. iOS compilation can be checked through the
optional Codemagic workflow; it does not produce a signed installable app.

## Prototype security and privacy

BLE reads and writes currently require no pairing or authentication. A nearby
compatible client can connect, read measurements/history, and set the clock.
Only one phone connects at a time. CSV sharing is user initiated and includes
timestamps and a device identifier. Downloaded history remains in phone memory
until disconnection; exported copies remain with the receiving application.

## Licensing

[LICENSING.md](LICENSING.md) identifies dependencies and their terms.
[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) retains package notices.
The team has not selected a project-wide reuse license for original SiteSense
code, documentation, or artwork. Third-party licenses apply to their respective
components. The app's information button displays software notices.

## Acknowledgements

SiteSense was developed by Wei Wen Wang, Lis Villanueva, Cherilyn Surianto,
Tsung Lin Hsieh, and Zheng Lu.

We thank Infineon, Dr. Mark Brehob, James Carl, and GSIs Alec Zettel,
Frederick (Yihang) Yin, and Sam Desai for their support, guidance, and feedback.
The firmware builds on the team's earlier `blinky`, `Temperature_sensor`, and
`SD_card_nRF` prototypes, using Nordic nRF Connect SDK, Zephyr, and FatFs.
The mobile app uses Flutter and the packages credited in the licensing guide.

## AI assistance

OpenAI ChatGPT/Codex assisted with code development, debugging, documentation,
the architecture illustration, app artwork, and analysis of the outdoor log.
The team is responsible for reviewing the implementation and reported results.
