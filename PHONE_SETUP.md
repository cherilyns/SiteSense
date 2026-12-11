# BLE diagnostics with nRF Connect

For ordinary use, install the [SiteSense app](sitesense_mobile/README.md).
This guide is for inspecting the node's custom service with Nordic's
nRF Connect for Mobile. It applies to the current firmware and ver7 pin map.

## Connect

1. Build and program the intended board using [Build and installation](docs/BUILD.md).
2. Insert a FAT-formatted microSD card with power off, connect the sensors, and
   power the node. Missing sensors produce invalid values; failed storage does
   not prevent the BLE service from being inspected.
3. Enable phone Bluetooth and grant the mobile application's requested permissions.
4. Disconnect any existing SiteSense app connection. The node accepts one phone.
5. In nRF Connect, scan, select **SiteSense**, connect, and expand service
   `47300000-1027-4000-8000-536974655365`.
6. Read characteristics as UTF-8 text, or subscribe for updates. No system-settings
   pairing step is required. Re-enable subscriptions after reconnecting.

## Live characteristics

Each UUID ends in `-1027-4000-8000-536974655365`. The table gives its first group.
All 16 live fields support Read and Notify; the separate time/history endpoint
supports Read and Write.

| UUID first group | Live value |
| --- | --- |
| `47300001` | Sample uptime, ms |
| `47300002` | Temperature, °C |
| `47300003` | Solar irradiance, W/m² |
| `47300004` | Wind pulse count |
| `47300005` | Wind counting window, ms |
| `47300006` | Wind frequency, Hz |
| `47300007` | Irradiance status |
| `47300008` | Temperature status |
| `47300009` | Wind status |
| `4730000a` | Last SD-write result |
| `4730000b` | Sample sequence |
| `4730000c` | Wind speed, m/s |
| `4730000e` | Solar-panel voltage, V |
| `4730000f` | Battery voltage, V |
| `47300010` | Panel-voltage status |
| `47300011` | Battery-voltage status |

Status zero means a valid measurement; a negative status denotes an error.
`WAIT` means a sample has not completed, `INVALID` denotes a failed reading,
and `OUT_OF_RANGE` denotes a value exceeding the text buffer. A zero wind value
can represent calm air or a disconnected reed switch.

Sampling is approximately every 10 seconds with a phone connected and every
60 seconds otherwise. SD records are saved about every 60 seconds. Timing can
be extended by sensor/storage operations. Notifications arrive field by field;
the sequence notification alone is not an atomic snapshot. The SiteSense app
checks sequence and uptime before and after reading all fields.

## Time and history

Characteristic `4730000d-1027-4000-8000-536974655365` handles clock synchronization
and history. Write UTF-8 commands with response:

| Command | Meaning |
| --- | --- |
| `T<unix_ms>` | Set UTC milliseconds for this boot |
| `H<hour>` | Select a UTC epoch-hour file |
| `R<offset>` | Prepare up to 160 bytes at the given byte offset |
| Read result `0x01` | Data is still being prepared; poll again |
| Empty read | End of file, including a missing hourly file |
| Other successful read | CSV bytes; storage failures return a GATT error |

`H0` selects legacy `POWER.CSV` for service tools. New recordings use
`Hxxxxxxx.CSV`; unsynchronized samples use `UNDATED.CSV`. For date selection,
progress, cancellation, and export, use the SiteSense app rather than manually
transferring a whole dataset. See [Hourly history](HOURLY_HISTORY.md).

## Verify operation

- Confirm that uptime and sequence advance.
- Change sensor conditions and check values and their independent statuses.
- Check that the SD-write result reports success, then inspect the hourly files
  after powering down safely. Preserve earlier records before testing again.
- Reconnect with the SiteSense app to set the UTC clock after every restart.

If the node is missing, check power, phone permissions, and another active client.
If a value is invalid, check its power, wiring, and status rather than assuming
Bluetooth failed. For DK bench wiring, observe the P0.08/debugger conflict in the
[hardware guide](docs/HARDWARE.md).

BLE currently has no pairing, authentication, or encrypted-access requirement.
The service permits clock/history writes as well as measurement reads. It is a
prototype interface, not a read-only or authenticated service.
