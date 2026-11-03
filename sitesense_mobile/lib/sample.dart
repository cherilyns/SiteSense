import 'dart:convert';

const fieldNames = <int, String>{
  1: 'Uptime (ms)',
  2: 'Temperature (°C)',
  3: 'Solar irradiance (W/m²)',
  4: 'Wind pulses',
  5: 'Wind window (ms)',
  6: 'Wind frequency (Hz)',
  7: 'Solar status',
  8: 'Temperature status',
  9: 'Wind status',
  10: 'SD last write',
  11: 'Sample sequence',
  12: 'Wind speed (m/s)',
  14: 'Solar panel voltage (V)',
  15: 'Battery voltage (V)',
  16: 'Solar voltage status',
  17: 'Battery voltage status',
};

String decodeValue(List<int> bytes) => utf8.decode(bytes).trim();

class Sample {
  Sample(this.time, this.device, Map<int, String> values)
    : values = Map.unmodifiable(values);
  final DateTime time;
  final String device;
  final Map<int, String> values;
  int? get sequence => int.tryParse(values[11] ?? '');
  int? get uptime => int.tryParse(values[1] ?? '');

  double? measurement(int id) {
    final status = {2: 8, 3: 7, 12: 9, 14: 16, 15: 17}[id];
    if (status != null && values[status] != '0') return null;
    final value = double.tryParse(values[id] ?? '');
    return value != null && value.isFinite ? value : null;
  }

  Map<String, Object> toJson() => {
    'time': time.toUtc().toIso8601String(),
    'device': device,
    'values': values.map((k, v) => MapEntry('$k', v)),
  };
  factory Sample.fromJson(Map<String, dynamic> json) => Sample(
    DateTime.parse(json['time'] as String),
    json['device'] as String,
    (json['values'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(int.parse(k), v as String),
    ),
  );
}

// Firmware stores all fields together but exposes them through separate reads.
// Both sequence and uptime must remain unchanged across the read transaction.
bool stableSnapshot(
  String beforeSequence,
  String beforeUptime,
  Map<int, String> fields,
  String afterSequence,
  String afterUptime,
) =>
    int.tryParse(beforeSequence) != null &&
    int.tryParse(beforeUptime) != null &&
    fields.length == fieldNames.length &&
    fields[11] == beforeSequence &&
    fields[1] == beforeUptime &&
    beforeSequence == afterSequence &&
    beforeUptime == afterUptime;

String samplesCsv(List<Sample> samples) {
  String cell(String value) => '"${value.replaceAll('"', '""')}"';
  return [
    ['recorded_at_utc', 'device', ...fieldNames.values].map(cell).join(','),
    ...samples.map(
      (s) => [
        s.time.toUtc().toIso8601String(),
        s.device,
        ...fieldNames.keys.map((id) => s.values[id] ?? ''),
      ].map(cell).join(','),
    ),
  ].join('\r\n');
}

// POWER.CSV (and legacy HISTORY.CSV) uses UTC milliseconds; zero means the node had no clock yet.
Sample? parseSdRecord(String line, String device) {
  final f = line.trim().split(',');
  if (f.length != 11 && f.length != 15) {
    throw const FormatException('Invalid SD record');
  }
  final timestamp = int.tryParse(f[0]);
  if (timestamp == null || timestamp < 0) {
    throw const FormatException('Invalid SD timestamp');
  }
  if (timestamp == 0) return null;
  return Sample(
    DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true),
    device,
    {
      1: f[1],
      2: f[3],
      3: f[2],
      4: f[6],
      5: f[7],
      6: f[8],
      7: f[4],
      8: f[5],
      9: f[10],
      10: 'SAVED',
      11: '',
      12: f[9],
      if (f.length == 15) ...{14: f[11], 15: f[12], 16: f[13], 17: f[14]},
    },
  );
}
