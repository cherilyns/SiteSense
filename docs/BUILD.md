# Build and installation

Run firmware commands from the repository root and Flutter commands from
`sitesense_mobile/`. No build command below flashes hardware unless explicitly stated.

## Prerequisites

| Component | Version used in this project |
| --- | --- |
| Firmware SDK | Nordic nRF Connect SDK v3.4.1, with its matching toolchain |
| Firmware board target | `nrf52840dk/nrf52840` plus the supplied `app.overlay` |
| Mobile framework | Flutter 3.47.8 / Dart 3.13.7 |
| Android | SDK platform 37; JDK 17 or a compatible Android Studio JDK |
| KiCad | 10.0, including standard libraries |
| Host logger test | GCC with C99 support |
| CSV utilities | Python 3.10 or newer; standard library only |

The firmware is an application inside an installed nRF Connect SDK workspace,
not a complete SDK distribution. Install the SDK through Nordic's tooling and
open its terminal before building. The Flutter dependency lockfile is committed.

## Firmware from an SDK terminal

```powershell
.\build_phone_demo.ps1
```

The script uses `west` and `ZEPHYR_BASE` from the SDK terminal. It builds the
DK board target with the custom E73 PCB pin/clock overlay into `build_ble/`.
This board target name does not mean every DK pin is available without hardware
changes; see the [wiring guide](HARDWARE.md).

For a Windows installation outside an SDK terminal, supply the installed paths:

```powershell
.\build_phone_demo.ps1 -SdkRoot 'C:\ncs\v3.4.1' -ToolchainRoot 'C:\ncs\toolchains\YOUR_TOOLCHAIN'
```

Replace the toolchain path with the folder containing its `environment.json`.
The same values can be supplied through `SITESENSE_SDK_ROOT` and
`SITESENSE_TOOLCHAIN_ROOT`. No machine-specific path is embedded in the script.
Use `-BuildDirectory` to select another output folder.

On Linux/macOS, use the matching SDK terminal directly:

```sh
west build -b nrf52840dk/nrf52840 . -d build_ble --pristine=auto
```

## Program the board

First verify power and the [DK P20 to PCB J10 connections](HARDWARE.md#program-the-ver7-pcb-through-the-dk).
Use the intended DK probe's J-Link serial number:

```powershell
$probeSerial = Read-Host 'Enter the intended DK J-Link serial number'
.\build_phone_demo.ps1 -Flash -ProbeSerial $probeSerial
```

The script builds first, then calls `west flash` with that probe serial. The
serial identifies the debugger, not whether its internal or external MCU is
selected. Confirm target voltage sense before flashing. No device is flashed
by GitHub Actions or the default build command.

## Android prototype installation

```powershell
cd sitesense_mobile
flutter pub get --enforce-lockfile
flutter build apk --debug
```

The installable debug APK is `build/app/outputs/flutter-apk/app-debug.apk`.
Install it on an Android phone using `flutter install --debug`, or use
`flutter run` with a USB-connected device. Debug signing is appropriate for
prototype testing, not store distribution.

## Android release signing

Release builds do not fall back to a debug signing key. Create a private upload
keystore and an ignored `sitesense_mobile/android/key.properties` file:

```properties
storeFile=/absolute/path/to/private-upload-keystore.jks
storePassword=YOUR_PRIVATE_STORE_PASSWORD
keyAlias=YOUR_KEY_ALIAS
keyPassword=YOUR_PRIVATE_KEY_PASSWORD
```

Use forward slashes for the path on Windows. The `storeFile` path is resolved
by the app's Gradle project; an absolute path avoids ambiguity. Never commit the
key or properties file. Follow [Flutter's signing guide](https://docs.flutter.dev/deployment/android#sign-the-app)
to create and manage the upload key. Then run `flutter build appbundle --release`.
The supplied setup keeps the existing app identifier `edu.sitesense.sitesense_mobile`.
Signing does not establish store approval or hardware validation.

## iOS and Codemagic

Native iOS compilation requires macOS/Xcode. The repository-root
[`codemagic.yaml`](../codemagic.yaml) sets `working_directory: sitesense_mobile`
and pins Flutter 3.47.8. Connect this existing repository to Codemagic and select
the `validate-ios` workflow. It analyzes, tests, and builds an unsigned `.app`.
No second repository is required, and the configuration has no automatic trigger
or publishing step. A cloud account/build is not created by checking in this file.

Unsigned output cannot be installed on an iPhone. For TestFlight, configure
Apple signing and distribution in your build service, using the existing bundle
identifier `edu.sitesense.sitesenseMobile` (verify it in the Xcode project).
Keep credentials in the service's secret store. See
[Codemagic configuration](https://docs.codemagic.io/yaml-basic-configuration/yaml-getting-started/)
and [iOS signing](https://docs.codemagic.io/flutter-code-signing/ios-code-signing/).

## Local checks

From the repository root:

```powershell
New-Item -ItemType Directory -Force build-host | Out-Null
gcc -std=c99 -Wall -Wextra -Werror -Iinclude src/sd_logger.c tests/logger_test.c -o build-host/logger_test.exe
.\build-host\logger_test.exe
python -m unittest discover -s tests -p 'test_*.py' -v
python tools/check_docs.py
```

From `sitesense_mobile/`:

```powershell
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build web --release
```

The bundled history fixture is synthetic and always tested. To additionally use
your own converted dataset, set `HOURLY_TEST_DIR` to its folder before running
the tests. This override must contain hourly CSV files and a conversion manifest.

[Validation](VALIDATION.md) distinguishes automated checks, native builds, and
tests on real hardware.
