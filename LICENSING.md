# Third-party software and licenses

SiteSense uses Nordic nRF Connect SDK and Zephyr for the firmware, FatFs for
microSD storage, and Flutter for the phone app. The tables below identify the
main dependencies and link to their license texts.

## Firmware and Flutter

| Component | Used for | License and source |
| --- | --- | --- |
| Nordic nRF Connect SDK 3.4.1 | nRF52840 firmware development | [Nordic 5-Clause](https://github.com/nrfconnect/sdk-nrf/blob/b20f8619ba9a5530f8c34b0a130d829947cfe55d/LICENSE); [local copy](licenses/NORDIC-SDK.txt) |
| Zephyr, as included in that SDK | RTOS, drivers, Bluetooth, and filesystem API | [Apache-2.0](https://github.com/zephyrproject-rtos/zephyr/blob/33fa6a7aac6a4401d16a67cb9f27a3483fa02dd6/LICENSE); [local copy](licenses/ZEPHYR.txt) |
| FatFs R0.16 by ChaN | FAT filesystem on the microSD card | [FatFs license](https://github.com/zephyrproject-rtos/fatfs/blob/f4ead3bf4a6dab3a07d7b5f5315795c073db568d/ff.c); [local copy](licenses/FATFS.txt) |
| Flutter 3.47.8 | Mobile UI and application templates | [BSD-3-Clause](https://github.com/flutter/flutter/blob/737ba8f885dc774b53b442759999a312c9461e4e/LICENSE); [local copy](licenses/FLUTTER.txt) |

The SDK and Flutter links point to the revisions in the local development
environment. The full SDK is not stored in this repository. Individual SDK
files and modules can have different licenses. Nordic's five-clause license
requires software covered by that license to be used with a Nordic
Semiconductor integrated circuit; SiteSense uses the nRF52840.

## Direct app dependencies

Versions are taken from [pubspec.lock](sitesense_mobile/pubspec.lock).

| Package | Used for | License |
| --- | --- | --- |
| flutter_reactive_ble 5.6.0 | Bluetooth communication | [BSD-3-Clause](https://pub.dev/packages/flutter_reactive_ble/versions/5.6.0/license) |
| fl_chart 1.3.0 | Measurement charts | [MIT](https://pub.dev/packages/fl_chart/versions/1.3.0/license) |
| share_plus 13.3.1 | CSV sharing | [BSD-3-Clause](https://pub.dev/packages/share_plus/versions/13.3.1/license) |
| permission_handler 13.0.2 | Phone permissions | [MIT](https://pub.dev/packages/permission_handler/versions/13.0.2/license) |
| device_info_plus 13.3.0 | Platform information | [BSD-3-Clause](https://pub.dev/packages/device_info_plus/versions/13.3.0/license) |
| shared_preferences 2.5.6 | Declared dependency; not used by the current app code | [BSD-3-Clause](https://pub.dev/packages/shared_preferences/versions/2.5.6/license) |
| cross_file 0.3.5+5 | File abstraction for CSV export | [BSD-3-Clause](https://pub.dev/packages/cross_file/versions/0.3.5%2B5/license) |
| cupertino_icons 1.0.9 | Icon font dependency | [MIT](https://pub.dev/packages/cupertino_icons/versions/1.0.9/license) |

[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) contains copyright notices
and license texts for the resolved Dart/Flutter packages, including transitive
and development dependencies. It is a dependency inventory, so it also lists
packages that are not used in a release build.

## Fonts and artwork

The app bundles Roboto Regular 2.137, with the embedded notice "Copyright 2011
Google Inc. All Rights Reserved." Its [Apache-2.0 license](sitesense_mobile/assets/fonts/LICENSE.txt)
is included with the font. The SiteSense app icon was created for this project
from [sitesense.svg](sitesense_mobile/assets/branding/sitesense.svg), with
ChatGPT/Codex assistance.

The app's information button opens the license page. Flutter registers package
notices, and [licenses.dart](sitesense_mobile/lib/licenses.dart) adds the
bundled font and Flutter template notices.

## SiteSense project code

A project-wide reuse license has not been selected for the original SiteSense
code, documentation, or artwork. The third-party licenses above apply to their
respective components.
