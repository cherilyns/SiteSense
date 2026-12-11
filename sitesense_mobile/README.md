# SiteSense mobile dashboard

Flutter app for live environmental readings, SD-card history, charts, and CSV
export over Bluetooth. Android was used during prototype development; iOS source
is included, but physical iPhone operation has not been established by the
available test record.

<img src="../docs/images/dashboard.png" alt="SiteSense live dashboard" width="250">

## Install and connect

1. Follow [Android prototype installation](../docs/BUILD.md#android-prototype-installation).
2. Power the SiteSense node with the matching firmware and a FAT-formatted SD card.
3. Enable Bluetooth and allow the requested Bluetooth/Nearby Devices permissions.
   Older Android versions may also require location permission/services for scanning.
4. Disconnect other BLE clients, tap **Find SiteSense**, and select the node.
5. The app synchronizes the node's UTC clock. Repeat this after every node restart.
6. Check live values and sensor/SD statuses. Choose an hour, dates, or the last
   24 hours to load history. Export the downloaded history before disconnecting
   if you need to retain it.

The station supports one phone connection. The app displays phone local time;
CSV exports retain UTC time and a device identifier. Downloaded history is held
in memory and cleared on disconnection. A failed/cancelled download preserves
the previous completed result. Missing hours are skipped; large ranges require
more time and memory. See [hourly logging and transfer](../HOURLY_HISTORY.md).

## Browser demo

From this folder, with Flutter on PATH:

```sh
flutter pub get --enforce-lockfile
flutter run -d chrome
```

On Windows, `./preview.ps1` starts the same preview. Click **Try demo** for
clearly labeled simulated values. The web preview does not connect to BLE and
does not demonstrate a physical sensor connection. Native Android/iOS builds
provide BLE access.

## Build and test

Use Flutter 3.47.8 / Dart 3.13.7. Run:

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build web --release
```

Tests cover parsing, invalid readings, coherent live reads, CSV export, layout,
and hourly transfer. The bundled synthetic fixture runs without an external
dataset. The optional `HOURLY_TEST_DIR` environment variable selects a larger
converted dataset for the same transfer test.

See [Build and installation](../docs/BUILD.md) for Android debug installation,
private release signing, and the repository-root Codemagic workflow. There is
no need to create a second repository for the app. The optional iOS workflow
compiles without signing; installation/TestFlight needs Apple signing and setup.

## Main files

| File | Responsibility |
| --- | --- |
| `lib/main.dart` | Dashboard, charts, and export UI |
| `lib/controller.dart` | Discovery, connection, coherent reads, and history state |
| `lib/sample.dart` | Live-field mapping, parsing, validation, and CSV export |
| `lib/sd_transfer.dart` | Hour selection, chunk assembly, timeouts, and cancellation |
| `lib/licenses.dart` | Bundled software and font notices |

## Licenses and privacy

Tap the dashboard information icon for software notices.
[Licensing](../LICENSING.md) identifies dependencies and versions.
[Security and privacy](../README.md#prototype-security-and-privacy) describes
unauthenticated BLE access, clock updates, and CSV sharing. The screenshot above
illustrates the interface, not sensor calibration.
