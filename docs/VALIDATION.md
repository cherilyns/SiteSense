# Validation and known limitations

This page distinguishes observations from physical tests, reproducible software
checks, and work not established by the available test record.

## Physical test evidence

| Test | Observation | Scope |
| --- | --- | --- |
| Outdoor logging | 1,903 records from Dec. 2, 2026, 23:36:27.519 EST to Dec. 4, 07:52:19.254 EST; 32 h 15 min 51.735 s. Maximum timestamp interval: 118.153 s. | Timestamp continuity is separate from validity of each sensor. |
| Environmental validity | 1,903 valid wind records, 1,601 valid temperature readings, and 568 valid irradiance readings. | Temperature has 302 invalid readings. Irradiance includes expected supply-off periods; gaps do not represent measured zeros. |
| Voltage monitoring | All 1,903 selected rows have valid voltage statuses. Battery range: 6.283–7.313 V; panel range: 0.429–22.074 V. | Status validity is not a calibration certificate. Daylight voltage rise is consistent with charging, not a measured energy balance. |
| Low-power current | Reported mean of valid readings: 1.51 mA over 20 minutes with panel and irradiance sensor disconnected. | Not full-system daytime current or evidence of indefinite autonomy. |
| Enclosure splashing | Five-minute informal faucet exposure; interior inspection found no water. | Uncontrolled flow/pressure; no formal IP rating or long-term rain/condensation claim. |
| Android development | The project report records installation on a Samsung Galaxy A55. | Does not establish all phone/OS compatibility. Physical iPhone validation is not documented. |

The outdoor summary is calculated from the selected test window in the team's
original `POWER (1).CSV`. The raw data link supplied with the report is
[available here](https://drive.google.com/file/d/1mciYwhAm-9Q52LRgMDHDfnAl8vFe1PCu/view?usp=sharing);
access is controlled by its owner. The filename alone does not identify a
firmware build. The available test notes do not tie every experiment to an exact
firmware/app commit, specify full reference-instrument methods, or explain all
temperature failures. No accuracy or long-term autonomy claim is inferred.

## Software checks

The [GitHub workflow](../.github/workflows/checks.yml) runs:

- C99 host logger tests for hourly naming, headers, valid/invalid values, and write failure.
- Python conversion tests for hour boundaries, unknown dates, source preservation,
  output collision, and incorrect headers.
- Markdown file/image link checks.
- Flutter formatting, static analysis, tests, and a release web build.

The Flutter suite covers record parsing, CSV escaping, coherent reads, UI layout,
download cancellation/timeouts, and a bundled synthetic hourly dataset. The
synthetic fixture is clearly labeled and is not used as experimental evidence.
An external converted dataset can be selected through `HOURLY_TEST_DIR`.

Local commands and tool versions are in [Build and installation](BUILD.md).
GitHub Actions results belong to the specific commit shown on each run. The
workflow does not flash hardware or certify the physical tests above.

### Cleanup verification, December 11, 2026

| Local check | Result |
| --- | --- |
| Firmware build using SDK v3.4.1 and the portable PowerShell script | Passed; no flashing performed |
| Host C99 logger test | Passed |
| Python CSV-conversion tests | 2 passed |
| Flutter 3.47.8 analysis | No issues |
| Flutter test suite, including the bundled hourly fixture | 19 passed, no skipped fixture test |
| Android debug APK | Built successfully |
| Release web build | Built successfully |
| Android release configuration without private signing keys | Rejected with setup instructions, as intended |
| Build/RTT PowerShell syntax and invalid-input handling | Passed |
| Local documentation links/images | Resolved |
| Codemagic configuration | Validated against the provider's JSON schema; cloud iOS build not run |

## Remaining implementation limits

- BLE access and clock writes are unauthenticated.
- The firmware uses a DK board definition plus the ver7 overlay; card detection
  is bypassed in the current overlay.
- Failed SD writes have no RAM backlog and are not recovered later.
- The clock needs phone synchronization after each power cycle.
- History is held in phone memory, without persistent cache or resumable download.
- Full-system power in daytime/nighttime states, measurement uncertainty,
  and extended outdoor performance require further physical characterization.

See the [hardware guide](HARDWARE.md) for programming connections and bench checks.
