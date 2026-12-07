# Hourly SD history

The node saves each dated reading to `Hxxxxxxx.CSV` in the SD card root.
`xxxxxxx` is the UTC Unix epoch hour, padded to seven digits. This fits FAT
8.3 filenames. Every file has the original POWER.CSV columns and its own header.
The first append after an hour boundary opens the next file automatically.
Records without a synchronized date go to `UNDATED.CSV` and cannot be selected
by calendar date. Connect the phone after restarting the node to synchronize time.

The phone has **Choose hour**, **Choose dates**, and **Load last 24 hours**.
The picker uses phone local time; requests use UTC epoch hours. Date ranges use
an exclusive end. The app reads only the intersecting hourly files, skips missing
files, and filters records precisely to the requested range. It reports progress
and offers cancellation. There is no total 45-second deadline. A stalled operation
still times out after 10 seconds. Downloads remain in phone memory, and a failed
or cancelled download leaves the previously loaded history intact. Resume and
disk caching are not implemented. Large date ranges still require proportional
transfer time and phone memory; hourly files do not make gigabytes instant.

## Test the supplied data on hardware

1. Install the newly built Android APK and flash the matching firmware. Building
   does not flash the node automatically. From this directory use
   `./build_phone_demo.ps1 -Flash` when ready to flash your connected board.
2. Power down the node and copy the `H*.CSV` files from
   `C:/Users/cheri/Downloads/POWER_hourly_test` to the SD card root. Copy
   `UNDATED.CSV` too if you want to retain those records. Do not copy a containing
   folder. Retain your original POWER.CSV as a backup; hourly reads do not use it.
3. Insert the card, power up, connect the phone, and choose a date/hour listed in
   `manifest.json`. The sample covers December 2–4, 2026 in UTC. Phone local dates
   may differ. For a full hour with 60 records, choose December 3, 2026, 06:00 UTC
   (01:00 on a phone set to America/New_York).
4. Check that one-hour download returns 60 readings, then try a date range.
   Newly recorded rows in the same selected hour can increase the count.

## Repartition another legacy file

```powershell
python tools/split_power_hourly.py 'C:/path/POWER.CSV' 'C:/path/new_output_folder'
```

The destination must not exist, preventing duplicate appends on reruns. The tool
streams the source without loading it all into RAM, preserves row field text,
normalizes line endings to LF, and verifies output hashes, counts and hour
membership. Unknown dates and malformed timestamps are preserved in UNDATED.CSV.
The original file is never modified. Source columns must match this firmware.

## Protocol and validation

`H<epoch-hour>` selects a file for that BLE connection, followed by the existing
`R<byte-offset>` request and characteristic read. H0 selects legacy POWER.CSV for
service tools. Missing hourly files return EOF; other storage errors remain errors.
Old firmware rejects H requests; the updated app reports a matching-firmware error.

The automated test uses the same `readHourlyLines` implementation as the app,
simulates explicit offset reads in 160-byte chunks, and parses all dated sample
rows. It does not emulate radio timing or establish a physical BLE connection.

```powershell
$env:HOURLY_TEST_DIR='C:/Users/cheri/Downloads/POWER_hourly_test'
cd sitesense_mobile
flutter test
flutter analyze
```

Host logger tests cover the hour boundary, header creation and undated records.
The firmware build checks the actual Zephyr/Bluetooth integration.
