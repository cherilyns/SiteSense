import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';

import 'sample.dart';
import 'sd_transfer.dart';

Uuid sensorUuid(int id) => Uuid.parse(
  '${(0x47300000 + id).toRadixString(16)}-1027-4000-8000-536974655365',
);

class SensorController extends ChangeNotifier {
  static const _historyChunkTimeout = Duration(seconds: 10);
  static const _liveRefreshInterval = Duration(seconds: 10);

  FlutterReactiveBle? _radio;
  FlutterReactiveBle get radio => _radio ??= FlutterReactiveBle();
  StreamSubscription<DiscoveredDevice>? _scan;
  StreamSubscription<ConnectionStateUpdate>? _connection;
  StreamSubscription<List<int>>? _notifications;
  Timer? _poll, _scanDeadline, _demoTimer, _connectDeadline;
  final devices = <String, DiscoveredDevice>{};
  final _saved = <Sample>[];
  final _simulated = <Sample>[];
  bool scanning = false, connected = false, demo = false, _reading = false;
  bool _disposed = false;
  int _generation = 0;
  String message = 'Connect to your nearby SiteSense node.';
  String? deviceId;
  Sample? latest;
  bool loadingHistory = false;
  bool _historyCancelled = false;

  void cancelHistory() {
    _historyCancelled = true;
    message = 'Cancelling SD history download...';
    _update();
  }

  DateTime? historyFrom, historyTo;
  int undatedRecords = 0;
  List<Sample> get history => List.unmodifiable(demo ? _simulated : _saved);
  bool get mobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<void> initialize() async {
    _update();
  }

  Future<void> loadHistory({DateTime? from, DateTime? to}) async {
    if (!connected || demo || loadingHistory) return;
    final end = to ?? DateTime.now();
    final start = from ?? end.subtract(const Duration(hours: 24));
    if (!start.isBefore(end)) {
      message = 'Choose an end date after the start date.';
      _update();
      return;
    }
    loadingHistory = true;
    final generation = _generation;
    final id = deviceId!;
    final rows = <Sample>[];
    var skipped = 0;
    _historyCancelled = false;
    final timer = Stopwatch()..start();
    var lastLiveRefresh = Duration.zero;
    message = 'Reading hourly history from SD card...';
    _update();
    try {
      while (_reading && generation == _generation) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      if (generation != _generation) return;
      await for (final line in readHourlyLines(
        from: start,
        to: end,
        write: (command) => radio.writeCharacteristicWithResponse(
          characteristic(13),
          value: utf8.encode(command),
        ),
        read: () => radio.readCharacteristic(characteristic(13)),
        isCurrent: () => generation == _generation && !_historyCancelled,
        onProgress: (completed, total, bytes) {
          message = 'SD hours: $completed/$total. Current file: $bytes bytes';
          _update();
        },
      )) {
        final sample = parseSdRecord(line, id);
        if (sample == null) {
          skipped++;
        } else if (!sample.time.isBefore(start) && sample.time.isBefore(end)) {
          rows.add(sample);
        }
        if (timer.elapsed - lastLiveRefresh >= _liveRefreshInterval) {
          await _refresh(duringHistory: true, timeout: _historyChunkTimeout);
          lastLiveRefresh = timer.elapsed;
        }
      }
      if (generation != _generation) return;
      rows.sort((a, b) => a.time.compareTo(b.time));
      _saved
        ..clear()
        ..addAll(rows);
      historyFrom = start;
      historyTo = end;
      undatedRecords = skipped;
      message =
          '${rows.length} SD records loaded. '
          '$skipped invalid records excluded. Undated logs are separate.';
    } on TimeoutException {
      if (generation != _generation) return;
      message = 'SD history timed out. Try again to reload history.';
    } catch (error) {
      if (generation != _generation) return;
      message = _historyCancelled
          ? 'SD history download cancelled.'
          : 'Hourly SD history unavailable: $error. Install matching firmware and hourly files.';
    } finally {
      if (generation == _generation) {
        loadingHistory = false;
        _update();
        unawaited(_refresh(duringHistory: true));
      }
    }
  }

  void _update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> scan() async {
    await disconnect();
    if (!mobile) {
      message = 'Bluetooth is available in the iPhone/Android app. Try demo mode here.';
      _update();
      return;
    }
    final generation = _generation;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final info = await DeviceInfoPlugin().androidInfo;
        final permissions = info.version.sdkInt >= 31
            ? [Permission.bluetoothScan, Permission.bluetoothConnect]
            : [Permission.locationWhenInUse];
        final result = await permissions.request();
        if (result.values.any((p) => !p.isGranted)) {
          throw Exception(
            'Allow Bluetooth/Nearby Devices permissions in Settings.',
          );
        }
      }
      if (generation != _generation) return;
      devices.clear();
      scanning = true;
      message =
          'Searching… keep SiteSense nearby and disconnect it in nRF Connect.';
      _update();
      _scan = radio
          .scanForDevices(
            withServices: [sensorUuid(0)],
            scanMode: ScanMode.lowLatency,
          )
          .listen(
            (device) {
              if (generation != _generation) return;
              devices[device.id] = device;
              _update();
            },
            onError: (Object error) {
              if (generation != _generation) return;
              unawaited(_stopScan());
              message =
                  'Scan failed: $error. Check Bluetooth and app permissions.';
              _update();
            },
          );
      _scanDeadline = Timer(const Duration(seconds: 12), () async {
        if (generation != _generation) return;
        await _stopScan();
        message = devices.isEmpty
            ? 'No node found. Power it on, enable Bluetooth, and disconnect nRF Connect.'
            : 'Select your SiteSense node below.';
        _update();
      });
    } catch (error) {
      message = '$error';
      scanning = false;
      _update();
    }
  }

  Future<void> _stopScan() async {
    _scanDeadline?.cancel();
    await _scan?.cancel();
    _scan = null;
    scanning = false;
  }

  Future<void> connect(DiscoveredDevice device) async {
    await disconnect();
    final generation = _generation;
    deviceId = device.id;
    latest = null;
    message =
        'Connecting to ${device.name.isEmpty ? 'SiteSense' : device.name}…';
    _update();
    // Bound the UI's connecting state even if the native connection stream stalls.
    _connectDeadline = Timer(const Duration(seconds: 20), () {
      if (generation != _generation || connected) return;
      unawaited(
        disconnect(
          reason:
              'Connection timed out. Close nRF Connect and other Bluetooth apps, '
              'restart the node, then scan again.',
        ),
      );
    });
    _connection = radio
        .connectToDevice(
          id: device.id,
          servicesWithCharacteristicsToDiscover: {
            sensorUuid(0): List.generate(17, (i) => sensorUuid(i + 1)),
          },
          connectionTimeout: const Duration(seconds: 15),
        )
        .listen(
          (state) {
            if (generation != _generation) return;
            if (state.connectionState == DeviceConnectionState.connected) {
              _connectDeadline?.cancel();
              connected = true;
              message = 'Connected · reading sensors…';
              _update();
              unawaited(_startReadings(generation));
            } else if (state.connectionState ==
                DeviceConnectionState.disconnected) {
              unawaited(
                disconnect(reason: 'Disconnected. Scan again to reconnect.'),
              );
            }
          },
          onError: (Object error) {
            if (generation != _generation) return;
            unawaited(disconnect(reason: 'Connection failed: $error'));
          },
        );
  }

  QualifiedCharacteristic characteristic(int id) => QualifiedCharacteristic(
    serviceId: sensorUuid(0),
    characteristicId: sensorUuid(id),
    deviceId: deviceId!,
  );

  Future<void> _startReadings(int generation) async {
    // Sequence notifications prompt coherent reads; polling also recovers lost updates.
    _notifications = radio
        .subscribeToCharacteristic(characteristic(11))
        .listen(
          (_) {
            if (generation == _generation) unawaited(refresh());
          },
          onError: (Object error) {
            if (generation != _generation) return;
            message =
                'Notifications unavailable; polling every 12 seconds. $error';
            _update();
          },
        );
    _poll = Timer.periodic(
      const Duration(seconds: 12),
      (_) => unawaited(refresh()),
    );
    await refresh();
    if (generation != _generation) return;
    try {
      await radio.writeCharacteristicWithResponse(
        characteristic(13),
        value: utf8.encode('T${DateTime.now().millisecondsSinceEpoch}'),
      );
      if (generation == _generation) await loadHistory();
    } catch (error) {
      if (generation == _generation) {
        message = 'Clock/history unavailable. Update node firmware: $error';
        _update();
      }
    }
  }

  Future<void> refresh() => _refresh();

  Future<void> _refresh({bool duringHistory = false, Duration? timeout}) async {
    if (!connected || _reading || demo || (loadingHistory && !duringHistory)) {
      return;
    }
    _reading = true;
    final timer = Stopwatch()..start();
    final generation = _generation;
    final id = deviceId!;
    Future<String> read(int field) async {
      if (generation != _generation) throw StateError('Live read cancelled');
      const readTimeout = Duration(seconds: 4);
      final budget = timeout == null ? readTimeout : timeout - timer.elapsed;
      if (budget <= Duration.zero) {
        throw TimeoutException('Live read timed out');
      }
      return decodeValue(
        await radio
            .readCharacteristic(characteristic(field))
            .timeout(budget < readTimeout ? budget : readTimeout),
      );
    }

    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final before = await read(11), beforeUptime = await read(1);
        final fields = <int, String>{};
        for (final field in fieldNames.keys) {
          if (generation != _generation) return;
          fields[field] = await read(field);
        }
        final after = await read(11), afterUptime = await read(1);
        if (generation != _generation) return;
        if (stableSnapshot(before, beforeUptime, fields, after, afterUptime)) {
          final sample = Sample(DateTime.now(), id, fields);
          // Uptime disambiguates a firmware reboot that restarts the sequence.
          final changed =
              latest?.sequence != sample.sequence ||
              latest?.uptime != sample.uptime;
          if (changed) {
            latest = sample;
          }
          if (!loadingHistory && !duringHistory) {
            message = 'Connected · live readings';
          }
          _update();
          return;
        }
      }
      if (!loadingHistory && !duringHistory) {
        message =
            'Waiting for a complete sample. Try Refresh in a few seconds.';
        _update();
      }
    } catch (error) {
      if (generation == _generation && !loadingHistory && !duringHistory) {
        message = 'Could not read sensors: $error';
        _update();
      }
    } finally {
      if (generation == _generation) _reading = false;
    }
  }

  Future<void> disconnect({String? reason}) async {
    _generation++;
    _connectDeadline?.cancel();
    message =
        reason ?? 'Disconnected. Connect to read history from the SD card.';
    loadingHistory = false;
    _saved.clear();
    historyFrom = null;
    historyTo = null;
    latest = null;
    _reading = false;
    connected = false;
    if (demo) {
      latest = null;
      deviceId = null;
    }
    demo = false;
    _demoTimer?.cancel();
    _poll?.cancel();
    _update();
    await _stopScan();
    await _notifications?.cancel();
    _notifications = null;
    await _connection?.cancel();
    _connection = null;
    message =
        reason ?? 'Disconnected. Connect to read history from the SD card.';
    _update();
  }

  Future<void> startDemo() async {
    await disconnect();
    demo = true;
    deviceId = 'DEMO';
    _simulated.clear();
    for (var i = 0; i < 90; i++) {
      _demoPoint(DateTime.now().subtract(Duration(seconds: (89 - i) * 10)), i);
    }
    message = 'DEMO · simulated values, not your sensors';
    _update();
    _demoTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _demoPoint(DateTime.now(), _simulated.length);
      _update();
    });
  }

  void _demoPoint(DateTime time, int i) {
    latest = Sample(time, 'DEMO', {
      1: '${i * 10000}',
      2: (23 + sin(i / 8)).toStringAsFixed(6),
      3: '${(600 + 90 * sin(i / 12)).round()}',
      4: '12',
      5: '10000',
      6: '1.200',
      7: '0',
      8: '0',
      9: '0',
      10: 'SAVED',
      11: '$i',
      12: (0.8 + 0.4 * sin(i / 5)).toStringAsFixed(3),
      14: (18 + sin(i / 8)).toStringAsFixed(3),
      15: (6.4 + 0.1 * sin(i / 10)).toStringAsFixed(3),
      16: '0',
      17: '0',
    });
    _simulated.add(latest!);
    if (_simulated.length > 5000) _simulated.removeAt(0);
  }

  Future<void> clearHistory() async {
    _saved.clear();
    historyFrom = null;
    historyTo = null;
    _update();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(disconnect());
    super.dispose();
  }
}
