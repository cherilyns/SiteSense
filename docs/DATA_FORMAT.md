# Measurement records

The node appends the latest sample approximately every 60 seconds. Sampling is
approximately every 10 seconds with a BLE connection and every 60 seconds otherwise.
Sensor/storage operations can extend those intervals. A saved row is not a
one-minute average; wind speed covers its recorded counting window.

## Files and time

- `Hxxxxxxx.CSV`: one UTC epoch hour, padded to seven digits for FAT 8.3 naming.
- `UNDATED.CSV`: rows made before the phone synchronizes the current boot's clock.
- Old `POWER.CSV`, `HISTORY.CSV`, and wind-only files are retained separately.

`unix_ms` is UTC milliseconds at sample start, or zero before synchronization.
`uptime_ms` is milliseconds since boot and resets after a restart. The phone
must synchronize each new boot. See [Clock setup](../TIME_SETUP.md).

## Current CSV schema

| Column | Meaning |
| --- | --- |
| `unix_ms` | UTC milliseconds, zero if undated |
| `uptime_ms` | Milliseconds since boot |
| `solar_irradiance_wm2` | Irradiance, W/m² |
| `temperature_c` | Signed temperature, °C |
| `solar_status` | Irradiance status |
| `temperature_status` | Temperature status |
| `wind_pulses` | Accepted reed-switch closures |
| `wind_window_ms` | Actual counting duration, ms |
| `wind_frequency_hz` | Closures per second |
| `wind_speed_m_s` | Wind speed, m/s |
| `wind_status` | Wind input status |
| `solar_voltage_v` | Panel voltage, V |
| `battery_voltage_v` | Battery voltage, V |
| `solar_voltage_status` | Panel-voltage status |
| `battery_voltage_status` | Battery-voltage status |

## Interpret validity

Status `0` means a successful reading. Failed sensor values are blank with a
nonzero status, while other valid fields in the row remain useful. Do not turn
missing readings into zeros or interpolate them without explaining the method.
Zero wind pulses can mean calm wind or a disconnected sensor. The irradiance
sensor supply is switched off under low panel voltage, so irradiance gaps are
not automatically logging failures.

Battery/panel values are derived from the ADC and divider ratios. Wind uses
SparkFun's conversion of one closure/second to 2.4 km/h. Neither a status-zero
reading nor decimal precision establishes measurement accuracy.

The app accepts the current 15-column schema and an older 11-column record.
Exported app CSV is a separate, quoted format containing UTC time, device
identifier, and live-field labels. Keep the raw node CSV when reproducing an analysis.
