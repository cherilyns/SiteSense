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
    final status = {2: 8, 3: 7, 12: 9}[id];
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
    fields.length == 12 &&
    fields[11] == beforeSequence &&
    fields[1] == beforeUptime &&
    beforeSequence == afterSequence &&
    beforeUptime == afterUptime;

String samplesCsv(List<Sample> samples) {
  String cell(String value) => '"${value.replaceAll('"', '""')}"';
  return [
    ['received_at_utc', 'device', ...fieldNames.values].map(cell).join(','),
    ...samples.map(
      (s) => [
        s.time.toUtc().toIso8601String(),
        s.device,
        ...fieldNames.keys.map((id) => s.values[id] ?? ''),
      ].map(cell).join(','),
    ),
  ].join('\r\n');
}
