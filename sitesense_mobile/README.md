# SiteSense mobile dashboard

Flutter source for iPhone and Android, using the custom Bluetooth service already
in `../src/ble_sensors.c`. Update firmware and app together for voltage support.

## 1. Try it on your Windows laptop now

Open PowerShell and run:

```powershell
cd C:\path\to\SiteSense\sitesense_mobile
powershell -NoProfile -ExecutionPolicy Bypass -File .\preview.ps1
```

Chrome opens the app. Click **Try demo** to see simulated readings and five time
charts. This browser preview does NOT connect to Bluetooth; the actual BLE code
runs only in the installed iPhone/Android app. Demo data is explicitly labeled and
never mixed with stored sensor readings. No Apple membership is needed to preview.

If Chrome is unavailable, run this instead and open its localhost URL in Edge:

```powershell
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8765
```

Install Flutter stable and add it to PATH before running these commands.
The preview script can also use the optional local SDK at `../../.tools/flutter`.

## 2. What the app does

- Finds nearby nodes advertising service `47300000-1027-4000-8000-536974655365`.
- Reads all 16 UTF-8 fields, subscribes to the sequence notification, and polls
  every 12 seconds as a fallback. New samples normally arrive every 10 seconds.
- Shows temperature, solar irradiance, wind speed, solar panel voltage, battery voltage, all statuses, and raw fields.
- Reads historical records directly from the node's SD card over Bluetooth.
  Connecting loads the last 24 hours; **Choose dates** selects an inclusive local
  calendar date range. **Load last 24 hours** refreshes the default range.
- Plots temperature, irradiance, and wind speed using SD recording timestamps,
  with 5-minute, 30-minute, and all-loaded views. Tap points for values.
- Exports the loaded history to CSV through the phone share sheet. History stays
  only in memory; old phone-saved readings are ignored.
- Marks stale/disconnected live readings and breaks history chart lines at invalid
  samples or gaps longer than 90 seconds. Invalid data is never converted to zero.
- Reconnects when you choose Find SiteSense and select the node again.

The node logs immediately after startup, then every minute, even without the app.
Live BLE measurements remain every 10 seconds. Update the firmware as well as the
app: SD download requires characteristic 13 and matching hourly CSV files.
See [HOURLY_HISTORY.md](../HOURLY_HISTORY.md) for migration and the protocol.
Existing `WINDSPD.CSV` files are preserved but lack calendar timestamps and are
excluded from date queries.

Connecting synchronizes the node clock from the phone. Connect once after every
node reboot; records logged before that synchronization are undated and excluded
from date searches. The node keeps time while powered after synchronization.
Downloads read only the hourly files intersecting the selected range. Choose
one hour, dates, or the last 24 hours. Progress and cancellation are available;
each transfer operation times out after 10 seconds, with no overall deadline.
Larger ranges still take more time and memory. Keep the app open during download. A failed
download keeps the previous result; disconnecting clears downloaded history.

Each exported CSV includes a device identifier and UTC recording time. Charts
use local time. Exports include the loaded range for the connected node.

## 3. Install on your iPhone from Windows

Writing and previewing the code is free of Apple signing requirements. A native
iPhone build still needs macOS and Apple signing. You can use a cloud Mac rather
than buy one. No cloud service, repository upload, membership, or paid build has
been created by this project setup.

The suggested installation route is Codemagic plus TestFlight:

1. Obtain an Apple Developer Program membership when ready to install. Check
   whether your course or lab can distribute a test build through its account.
   An ordinary Apple ID by itself is not sufficient for TestFlight distribution.
2. Put the contents of THIS `sitesense_mobile` folder in a private Git repository.
   Include `ios`, `android`, `lib`, `assets`, `test`, `pubspec.yaml`, and
   `pubspec.lock`. Exclude `.dart_tool`, `build`, `.idea`, and local SDKs.
3. Connect that repository to Codemagic. The included `codemagic.yaml` runs tests
   and compiles an UNSIGNED iPhone app on a cloud Mac. That workflow checks native
   compilation; its `.app` artifact cannot be installed on your iPhone.
4. For installation, use Codemagic's Flutter Workflow Editor to create a signed
   iOS release workflow. Connect your Apple Developer/App Store Connect account,
   configure automatic iOS code signing for App Store distribution, and configure
   publishing to TestFlight. Keep signing keys inside the service's secret store.
   The current bundle ID is `edu.sitesense.sitesenseMobile`; verify the exact ID in
   `ios/Runner.xcodeproj/project.pbxproj`, register it in your Apple account, and
   create a matching App Store Connect app record. Change it if already taken.
5. Build and upload. When Apple finishes processing, add yourself as an internal
   tester and install **TestFlight** on the iPhone to accept the build.

Follow the current service instructions rather than guessing credential fields:

- https://docs.codemagic.io/flutter-code-signing/ios-code-signing/
- https://docs.codemagic.io/flutter-publishing/app-store-connect/
- https://developer.apple.com/testflight/

Building/installing requires internet. Receiving readings afterward needs only
Bluetooth; Wi-Fi and cellular data can be off. TestFlight builds expire and must
be renewed; this is a prototype distribution route, not permanent deployment.

## 4. First live phone connection

1. Power on the node with the existing BLE firmware.
2. Disconnect SiteSense in nRF Connect: firmware accepts one phone connection.
3. Open SiteSense, allow Bluetooth access, and tap **Find SiteSense**.
4. Tap the discovered node. Readings should appear after connection and sampling.
5. Keep the app open. Check that sample sequence changes and charts gain points.
6. Turn off Wi-Fi and cellular data while leaving Bluetooth enabled; verify live updates.
7. Warm the temperature sensor, turn the wind cups, and change sunlight to verify
   each measurement. Check SD status and sensor error fields if values are invalid.
8. Choose a date range and export CSV. Disconnect and reconnect to verify that history is downloaded again from SD.

On Android, install a debug APK after configuring the Android SDK, or run with
`flutter run` on a USB-connected Android phone. Android 12+ asks for Nearby Devices;
older Android versions require location permission (and may require Location enabled).
The generated Android release configuration uses a debug signing key; set up a
real signing key before any Play Store distribution.

## 5. Edit and validate

Open this folder in VS Code. Main files:

- `lib/main.dart`: dashboard, charts, and CSV share sheet.
- `lib/controller.dart`: BLE discovery, connection, coherent reads, storage, demo.
- `lib/sample.dart`: UTF-8 parsing, status validation, UUID field mapping, CSV.
- `ios/Runner/Info.plist`: Bluetooth permission description.
- `android/app/src/main/AndroidManifest.xml`: Android Bluetooth permissions.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build web
```

The tests include phone-size layout, parsing, invalid values, CSV escaping,
mixed-cycle rejection, and demo/history separation. The preview test writes
`build/dashboard-preview.png`. Windows checks do not validate native iOS/Android
compilation or prove Bluetooth behavior on hardware; cloud/device tests remain.

Firmware detail: wind speed is notified AFTER sequence in the current C loop.
The app therefore reads all fields and checks sequence AND uptime before and
after each read batch instead of assuming notification arrival order is atomic.
Changed batches are retried. Install matching firmware and app versions.

## Third-party licenses

Tap the information icon in the dashboard to view package licenses and the
bundled Roboto font notice. [Third-party software and licenses](../LICENSING.md)
lists the dependencies, versions, and original license sources. Full notices
are in [THIRD_PARTY_NOTICES.txt](../THIRD_PARTY_NOTICES.txt).

Project acknowledgements and AI assistance are described in the
[main README](../README.md#acknowledgements). The
[security and privacy section](../README.md#prototype-security-and-privacy)
describes the current BLE access limits and CSV sharing behavior.
