# Hourly SD history

New records are saved to `Hxxxxxxx.CSV`, where `xxxxxxx` is the UTC Unix epoch
hour padded to seven digits. Each file has the same 15-column header. The first
append after an hour boundary selects the next file. Before clock synchronization,
records go to `UNDATED.CSV` and cannot be selected by calendar date. Connect the
phone after restarting the node to synchronize time.

See [Data format](docs/DATA_FORMAT.md) for columns, units, and validity rules.

## Download in the app

The app offers **Choose hour**, **Choose dates**, and **Load last 24 hours**.
Selection uses phone local time; transfer uses UTC epoch hours. Calendar-date
selection includes the final selected day by using the following midnight as an
exclusive end. Only intersecting files are requested and records are filtered
to the selected interval. Missing files are skipped.

Progress and cancellation are available. A stalled operation times out after
10 seconds; there is no overall download deadline. A failed or cancelled transfer
retains the previous completed result. Disconnection clears downloaded history.
Resume and disk caching are not implemented. Keep the app open during downloads.

## Convert an older POWER.CSV

From the repository root:

```sh
python tools/split_power_hourly.py /path/to/POWER.CSV /path/to/new_hourly_folder
```

The destination must not already exist. The tool streams the original file,
preserves row field text, normalizes line endings to LF, and verifies row counts,
hashes, and UTC-hour membership. Unknown or malformed dates remain in
`UNDATED.CSV`. The source is never modified. A JSON manifest records the output.

With station power off, back up the card, then copy the generated `H*.CSV` files
to its root. Retain `UNDATED.CSV` if needed. Do not overwrite an existing same-hour
recording without first reconciling its data. Legacy files can remain on the card;
normal hourly queries do not scan them.

## Protocol

The phone writes `H<epoch-hour>` to characteristic 13, writes `R<byte-offset>`,
then reads up to 160 bytes. A single `0x01` means pending; an empty read means EOF.
Reads use explicit offsets, so repeating a request does not advance a hidden
cursor. Missing files return EOF, while other storage failures return an error.
`H0` selects legacy `POWER.CSV` for service tools. Old firmware that does not
support hour selection cannot supply the current app's range downloads.

## Reproducible tests

From `sitesense_mobile/`, run `flutter test`. The checked-in fixture at
`test/fixtures/hourly/` is synthetic, includes missing/invalid readings and a
missing hour, and exercises the app's real transfer/parser code in 160-byte chunks.
It is not experimental evidence.

To use your own converted dataset instead:

```powershell
$env:HOURLY_TEST_DIR = 'C:/path/to/new_hourly_folder'
flutter test test/hourly_history_test.dart
Remove-Item Env:HOURLY_TEST_DIR
```

These tests simulate transport callbacks; they do not establish radio timing,
physical BLE transfer reliability, sensor accuracy, or hardware autonomy.
