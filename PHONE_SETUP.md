# View SiteSense readings on your phone

This firmware targets the nRF52840 DK. It uses your real sensors and existing
microSD logger. It adds a Bluetooth peripheral named **SiteSense** with readable,
notifiable text values. No phone app development or Internet connection is needed
to view measurements after the mobile app is installed.

## 1. Prepare the development kit

1. Use your nRF52840 DK (the existing project targets `nrf52840dk/nrf52840`).
2. Connect the DK's debugger USB port to your computer with a data-capable cable
   and turn the DK on. The debugger is used to program the board.
3. For the first Bluetooth connection test, sensors and an SD card are optional.
   Missing sensors appear as INVALID and a missing card appears as FAILED.
   There are no simulated measurement values.
4. To see actual readings, connect the sensors and SD using the project's
   README wiring table. Check wiring with power off. Insert an already
   FAT-formatted microSD card before powering on; this firmware does not format it.
5. Important existing DK wiring constraint: UART1 RX is P0.08, physically shared
   with the debugger VCOM transmitter. Do not connect the RS485 adapter output
   there until that debugger connection has been isolated according to the exact
   DK revision's hardware documentation. BLE does not resolve that conflict.
   If your working DK wiring differs from README, reconcile it before flashing.

## 2. Build and program the DK

Open PowerShell and run:

```powershell
Set-Location 'C:\Users\cheri\nrf_projects\renewable_node'
powershell -NoProfile -ExecutionPolicy Bypass -File .\build_phone_demo.ps1 -Flash
```

The script loads the SDK v3.4.1 toolchain installed on this computer, builds into
`build_ble`, and programs the connected DK only if the build succeeds. Connect
only the intended DK when flashing. Flashing replaces its current application.

To build without programming a board:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build_phone_demo.ps1
```

Alternatively, in nRF Connect for VS Code, open this `renewable_node` application,
add a build configuration with board `nrf52840dk/nrf52840`, SDK v3.4.1, and build
directory `build_ble`. Build and then Flash that configuration. Do not flash the
older `build` or `build_1` output; it does not contain these Bluetooth changes.

## 3. Install the phone app

1. Install **nRF Connect for Mobile** by Nordic Semiconductor from your phone's
   App Store or Google Play Store.
2. Turn Bluetooth on. Grant the Bluetooth/Nearby Devices permissions requested
   by the app. Some Android versions also require location permission and
   Location services for BLE scanning.
3. Keep the phone near the powered DK for the initial test.

## 4. Connect from inside nRF Connect

1. Open nRF Connect and open its scanner. Tap **Scan** if scanning has not started.
2. Find **SiteSense** and tap **Connect**. Connect inside nRF Connect; pairing
   through the phone's Bluetooth settings is not required by this firmware.
3. Wait for service discovery. On Android use the **CLIENT** tab.
4. Expand the custom service with UUID:
   `47300000-1027-4000-8000-536974655365`.
   The app may label it **Unknown Service**; that is normal for this custom UUID.
5. Expand a characteristic. Descriptions identify each value. If a description
   is not visible automatically, expand its descriptors and read **Characteristic
   User Description (0x2901)**. You can also identify each value by the UUID table below.

Do not create services in the phone app's GATT Server screen. The sensor firmware
already provides the service; the phone connects as its client.

## 5. Read each value and enable automatic updates

For each characteristic you want to watch:

1. Tap the characteristic's **Read** action (typically a down-arrow icon).
2. Select **UTF-8**, **Text**, or **String** as the value display format if the app
   initially shows hexadecimal. The precise label/menu varies between platforms
   and versions. All values in this service are text, not binary integers/floats.
3. Tap **Enable notifications / Subscribe** for that characteristic (commonly the
   multiple-down-arrow icon on Android). A plain Read retrieves only one value.
4. Keep the app open. Updates arrive at the end of each sampling cycle, normally
   about every 10 seconds. Initial sensor/SD setup and timeouts can delay samples.
5. Repeat for all 16 measurement characteristics if you want every available field. On each
   new connection, enable notifications again. You can always read the latest
   stored value immediately without waiting for the next notification.

Each UUID below ends with `-1027-4000-8000-536974655365`:

| UUID first group | Description | Example text | Meaning |
|---|---|---|---|
| 47300001 | Sample uptime (ms) | 30000 | Time since boot at sampling-cycle start |
| 47300002 | Temperature (C) | 23.500000 | DS18B20 reading in degrees Celsius |
| 47300003 | Solar irradiance (W/m2) | 650 | Solar sensor reading |
| 47300004 | Wind pulses | 12 | Reed switch closures in this window |
| 47300005 | Wind sample window (ms) | 10000 | Actual counting window duration |
| 47300006 | Wind frequency (Hz) | 1.200 | Pulses per second, not wind speed |
| 47300007 | Solar status (0=OK) | 0 | Zero is success; negative is a sensor error |
| 47300008 | Temperature status (0=OK) | 0 | Zero is success; negative is a sensor error |
| 47300009 | Wind status (0=OK) | 0 | Zero is success; negative is an input/setup error |
| 4730000a | SD last write | SAVED | SAVED or FAILED for the latest sample |
| 4730000b | Sample sequence | 4 | Increments each cycle; resets on reboot |
| 4730000c | Wind speed (m/s) | 0.800 | Frequency multiplied by 2/3 |

WAIT means a measurement cycle has not completed. INVALID means the relevant
sensor failed; look at its status characteristic. Zero wind pulses can mean calm
wind or a disconnected reed switch. OUT_OF_RANGE means a formatted value exceeds
the 20-byte text limit; values in the expected sensor ranges fit within that limit.
Wind speed uses the SparkFun conversion: 1 closure/second = 2.4 km/h.
It is averaged over the actual counting window and reported in m/s.
The new CSV is WINDSPD.CSV; older WINDLOG.CSV files are preserved.
Values arrive individually; the sequence notification is sent last, marking a
completed update batch. Notifications are live updates and are not a guaranteed
historical transfer protocol.

## 6. Check the complete demonstration

1. Observe the sample sequence increasing and uptime advancing.
2. With a working temperature sensor, warm it gently with your fingers and wait
   for the next sample; temperature should change.
3. Rotate the anemometer; pulses and frequency should increase. Stop it and wait
   for a full counting window; they should return to zero.
4. Change the solar sensor's illumination and watch irradiance.
5. Confirm SD last write says SAVED with a working card.
6. Disconnect in the app, scan and reconnect, then subscribe again. Sampling and
   SD logging should continue throughout.
7. Inspect WINDLOG.CSV on the card after stopping the node when a write has
   completed. It should contain the existing measurement columns.

## Troubleshooting and scope

- No SiteSense: verify the BLE build was flashed, power-cycle the DK, refresh the
  scan, check permissions, and disconnect any other phone. Only one phone can
  connect at a time. Connected devices stop advertising.
- Values show hex: change the display to UTF-8/Text/String. For example `30` in
  hex represents the text character `0`, not the numeric value 48.
- Values do not update: enable notifications for each characteristic, keep the
  app open, and check the sequence. Read manually to distinguish a subscription
  issue from sampling being delayed.
- INVALID / negative status: check sensor power, common ground, README pin
  assignments, the DS18B20 pull-up, and RS485 wiring/settings. Bluetooth can work
  even if a sensor fails.
- FAILED: check card insertion, FAT filesystem, power, and SPI connections. Live
  BLE measurements still work if SD logging fails.
- Old services shown: disconnect, refresh service discovery/clear the device's
  GATT cache if the app offers that option, and reconnect.
- Serial console messages include BLE advertising, connections, and errors.

nRF Connect shows current measurements in its characteristic list. For dated SD
history use the SiteSense app and the transfer feature documented below. Battery and
solar supply voltages are not available because the existing firmware does not
measure them. The phone interface is nRF Connect's characteristic list.

The E73 PCB requires its own verified board/pin/clock/power configuration before
flashing. This DK image is not a validated E73 production image. The BLE service
and phone procedure can remain the same when the firmware is ported.

This prototype exposes read-only measurements without pairing/authentication.

Reference: https://github.com/nordicsemi/Android-nRF-Connect/blob/main/documentation/README.md


## SD history and one-minute logging

Live sensor sampling remains every 10 seconds. The first sample after startup is
logged immediately, then SD writes occur every 60 seconds. New records go into
`HISTORY.CSV`, with `unix_ms` followed by the previous WINDSPD columns. Existing
`WINDSPD.CSV` is preserved; its uptime-only records cannot be assigned reliable
calendar dates and are not included in calendar searches.

Update both firmware and app. Connecting sets the node clock from the phone and
automatically downloads the last 24 hours. Use **Choose dates** for a local calendar
date range, including the entire end date, or **Load last 24 hours** to refresh.
History is read from SD over BLE and held only in app memory; live readings and
old phone storage are not used as history. Disconnecting clears the download.
The app scans the SD history file and filters by UTC timestamp, so large files
can take time to download. Export shares the loaded range.

The node has no configured persistent wall clock. Connect after every restart to
synchronize it. Logging continues while disconnected, but records before that
boot's first clock synchronization use timestamp zero and are excluded from date
searches. After synchronization, timestamps continue for the rest of that boot.

BLE characteristic 13 (`4730000d-1027-4000-8000-536974655365`) accepts UTF-8 writes
with response: `T<unix milliseconds>` to set the clock, or `R<byte offset>` to
snapshot up to 160 bytes of HISTORY.CSV. Read returns that snapshot; repeat reads
are idempotent. A single byte `0x01` means the SD worker is still reading: retry
the read without advancing the file offset. The app waits up to 10 seconds.
Advance only by actual CSV data bytes received. Empty data means EOF;
ATT errors indicate failures. Trailing incomplete CSV rows are ignored. All FAT
operations are serialized with a mutex. Firmware/app builds do not substitute
for testing with the physical SD card and phone.


## Current SD wiring test: all four signals moved

For the current DK firmware, power off before moving the SD signal wires:

| SD module | Nordic GPIO | DK Arduino label |
| --- | --- | --- |
| SCK / CLK | P0.28 | A2 |
| MOSI / DI | P0.29 | A3 |
| MISO / DO | P0.30 | A4 |
| CS / SS | P0.31 | A5 |
| GND | GND | GND |

VCC depends on the breakout module; this change does not select a supply voltage.
Both active and sleep pinctrl states use the new mapping. Rebuild and flash
`build_ble` after rewiring. Basic SD mount success/failure and file-open failure messages are enabled, along
with the last write result in each sensor line. Verbose SD, disk and filesystem
driver logs remain disabled. SD status is also available through Bluetooth. This pin change
cannot repair an unreadable card or incorrect module power.


## Bluetooth connection stack-overflow correction

The crash thread at `0x20002800` in the previous image was `bt_workq`; fault
address `0x20004e78` lay in the guard before its RX stack. The receive stack is
now explicitly 4096 bytes instead of 1024. `CONFIG_INIT_STACKS` also initializes
stack memory for debugging. SD file reads run on a separate 4096-byte worker
stack. GATT callbacks only queue reads or copy snapshots; pending reads return
`0x01`. In-flight results are discarded after disconnect. Update the app as well
for pending-read handling. Live sensor reads do not require an SD card.
The new image still needs connection, disconnect/reconnect, and SD-download
checks on the physical board and phone; a successful build is not hardware proof.

PCB ver4 adds voltage UUID IDs 14 (solar V), 15 (battery V), 16 (solar voltage status), and 17 (battery voltage status). ID 13 remains history/clock; history now reads POWER.CSV. See README.md for the current PCB pin table.
