import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sample.dart';

Uuid sensorUuid(int id) => Uuid.parse(
  '${(0x47300000 + id).toRadixString(16)}-1027-4000-8000-536974655365',
);

class SensorController extends ChangeNotifier {
  FlutterReactiveBle? _radio;
  FlutterReactiveBle get radio => _radio ??= FlutterReactiveBle();
  StreamSubscription<DiscoveredDevice>? _scan;
  StreamSubscription<ConnectionStateUpdate>? _connection;
  StreamSubscription<List<int>>? _notifications;
  Timer? _poll, _scanDeadline, _demoTimer;
  final devices = <String, DiscoveredDevice>{};
  final _saved = <Sample>[];
  final _simulated = <Sample>[];
  SharedPreferences? _preferences;
  Future<void> _writes = Future.value();
  bool scanning = false, connected = false, demo = false, _reading = false;
  bool _disposed = false;
  int _generation = 0;
  String message = 'Connect to your nearby SiteSense node.';
  String? deviceId;
  Sample? latest;
  static const storageKey = 'sitesense_readings_v1';
  List<Sample> get history => List.unmodifiable(demo ? _simulated : _saved);
  bool get mobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<void> initialize() async {
    try {
      _preferences = await SharedPreferences.getInstance();
      final raw = _preferences!.getString(storageKey);
      if (raw != null) {
        for (final row in jsonDecode(raw) as List) {
          _saved.add(Sample.fromJson(Map<String, dynamic>.from(row as Map)));
        }
      }
      if (_saved.length > 5000) _saved.removeRange(0, _saved.length - 5000);
    } catch (_) {
      message = 'Saved history could not be loaded. Live readings are still available.';
    }
    _update();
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
    _connection = radio
        .connectToDevice(
          id: device.id,
          servicesWithCharacteristicsToDiscover: {
            sensorUuid(0): List.generate(12, (i) => sensorUuid(i + 1)),
          },
          connectionTimeout: const Duration(seconds: 15),
        )
        .listen(
          (state) {
            if (generation != _generation) return;
            if (state.connectionState == DeviceConnectionState.connected) {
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
  }

  Future<void> refresh() async {
    if (!connected || _reading || demo) return;
    _reading = true;
    final generation = _generation;
    final id = deviceId!;
    Future<String> read(int field) async => decodeValue(
      await radio
          .readCharacteristic(characteristic(field))
          .timeout(const Duration(seconds: 4)),
    );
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
          if (latest?.sequence != sample.sequence ||
              latest?.uptime != sample.uptime) {
            latest = sample;
            _saved.add(sample);
            if (_saved.length > 5000) _saved.removeAt(0);
            _persist();
          }
          message = 'Connected · live readings';
          _update();
          return;
        }
      }
      message = 'Waiting for a complete sample. Try Refresh in a few seconds.';
      _update();
    } catch (error) {
      if (generation == _generation) {
        message = 'Could not read sensors: $error';
        _update();
      }
    } finally {
      if (generation == _generation) _reading = false;
    }
  }

  void _persist() {
    final encoded = jsonEncode(_saved.map((s) => s.toJson()).toList());
    _writes = _writes
        .then((_) async {
          final prefs = _preferences;
          if (prefs == null || !await prefs.setString(storageKey, encoded)) {
            throw Exception('Local storage unavailable');
          }
        })
        .catchError((Object error) {
          message = 'Readings received, but phone storage failed. Export CSV to keep them.';
          _update();
        });
  }

  Future<void> disconnect({String? reason}) async {
    _generation++;
    _reading = false;
    connected = false;
    if (demo) {
      latest = null;
      deviceId = null;
    }
    demo = false;
    _demoTimer?.cancel();
    _poll?.cancel();
    await _stopScan();
    await _notifications?.cancel();
    _notifications = null;
    await _connection?.cancel();
    _connection = null;
    message = reason ?? 'Disconnected. Saved readings remain on this phone.';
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
    });
    _simulated.add(latest!);
    if (_simulated.length > 5000) _simulated.removeAt(0);
  }

  Future<void> clearHistory() async {
    _saved.clear();
    latest = null;
    _persist();
    _update();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(disconnect());
    super.dispose();
  }
}
