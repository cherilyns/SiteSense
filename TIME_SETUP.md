# Set the logging clock after startup

The external 32.768 kHz crystal drives the nRF52840 system clock. The crystal
does not store a calendar date. This firmware gets UTC time from the phone once
connected and advances it using Zephyr uptime afterward. No phone connection is
needed to keep time during the rest of that boot. Reset or power loss clears it.

1. Build and flash the intended board using [Build and installation](docs/BUILD.md).
2. Make sure your phone's date and time are correct (automatic time is preferred).
3. After each node startup, open the SiteSense app and connect to the node.
   The existing app automatically sends UTC milliseconds on connection.
4. Check the SEGGER RTT log for `Clock synchronized from phone (UTC). Valid until reset.`
5. You can disconnect the phone. Measurements continue to be appended to
   the current hourly CSV file every 60 seconds. Each row's `unix_ms` is UTC milliseconds since
   1970-01-01, captured at the start of that sampling cycle. `uptime_ms` remains
   elapsed milliseconds since boot. Connecting a phone also updates the time again.

Before the first synchronization, logging continues with `unix_ms=0`; those rows
are undated and are not retroactively changed. The app excludes them from dated
history. A sample already started before synchronization also remains undated.

FAT file modification times now use the same clock, with FAT's two-second
resolution. Until synchronization they use 1980-01-01 to indicate unknown time.
The next dated write updates the current hourly file's modified time; old untouched files such
as HISTORY.CSV keep their old dates. FAT timestamps store UTC without a timezone
field, so Explorer's displayed time can differ from local time. CSV unix_ms is
the authoritative measurement timestamp.

For a manual test using nRF Connect for Mobile, connect and write a UTF-8 text
value `T` immediately followed by the current 13-digit Unix milliseconds to
characteristic `4730000d-1027-4000-8000-536974655365` (write with response).
The SiteSense app performs this step automatically.

Hardware check: connect the app, wait for a new saved row, disconnect and wait for
another row. Both should have advancing nonzero unix_ms. Reboot without connecting
and verify new rows have zero; reconnect and verify subsequent rows have current
time. The existing sampling and logging intervals are unchanged.

See [HOURLY_HISTORY.md](HOURLY_HISTORY.md) for current hourly filenames; undated records go to UNDATED.CSV.
