# SiteSense mobile dashboard

Flutter source for iPhone and Android, using the custom Bluetooth service already
in `../renewable_node/src/ble_sensors.c`. No firmware change is required.

## 1. Try it on your Windows laptop now

Open PowerShell and run:

```powershell
cd C:\Users\cheri\nrf_projects\sitesense_mobile
powershell -NoProfile -ExecutionPolicy Bypass -File .\preview.ps1
```

Chrome opens the app. Click **Try demo** to see simulated readings and three time
charts. This browser preview does NOT connect to Bluetooth; the actual BLE code
runs only in the installed iPhone/Android app. Demo data is explicitly labeled and
never mixed with stored sensor readings. No Apple membership is needed to preview.

If Chrome is unavailable, run this instead and open its localhost URL in Edge:

```powershell
..\.tools\flutter\bin\flutter.bat run -d web-server --web-hostname 127.0.0.1 --web-port 8765
```

The Flutter SDK was installed locally at `../.tools/flutter`. Your global PATH
was not changed. On another computer install Flutter stable and use `flutter`
in place of `..\.tools\flutter\bin\flutter.bat`.

## 2. What the app does

- Finds nearby nodes advertising service `47300000-1027-4000-8000-536974655365`.
- Reads all 12 UTF-8 fields, subscribes to the sequence notification, and polls
  every 12 seconds as a fallback. New samples normally arrive every 10 seconds.
- Shows temperature, solar irradiance, wind speed, all statuses, and raw fields.
- Plots three separate charts using phone receive time, with 5-minute,
  30-minute, and all-saved views. Tap chart points for values.
- Stores up to 5,000 received live samples locally and exports all retained
  fields to CSV through the phone share sheet. Use Save to Files for an offline copy.
- Marks stale/disconnected readings and breaks chart lines at invalid samples
  or gaps longer than 25 seconds. Invalid data is never converted to zero.
- Reconnects when you choose Find SiteSense and select the node again.

This is a foreground prototype: keep the app open and the phone awake while
recording. Background recording and automatic reconnection are not implemented.
The app can miss cycles while paused or disconnected. There is no SD-card history
download, and the phone does not fill missing readings with made-up values.
Local history is a convenience cache; export important sessions to CSV.

Each CSV includes a device identifier and UTC receive time. The chart uses the
phone's local time. Device uptime is also preserved; it is not a calendar date.
Charts show the currently selected node. CSV export includes all retained nodes.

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
8. Export CSV, disconnect, and restart the app to verify retained phone history.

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
..\.tools\flutter\bin\flutter.bat pub get
..\.tools\flutter\bin\flutter.bat analyze
..\.tools\flutter\bin\flutter.bat test
..\.tools\flutter\bin\flutter.bat build web
```

The tests include phone-size layout, parsing, invalid values, CSV escaping,
mixed-cycle rejection, and demo/history separation. The preview test writes
`build/dashboard-preview.png`. Windows checks do not validate native iOS/Android
compilation or prove Bluetooth behavior on hardware; cloud/device tests remain.

Firmware detail: wind speed is notified AFTER sequence in the current C loop.
The app therefore reads all fields and checks sequence AND uptime before and
after each read batch instead of assuming notification arrival order is atomic.
Changed batches are retried. No firmware changes were made.
