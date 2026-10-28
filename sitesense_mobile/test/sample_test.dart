import 'package:flutter_test/flutter_test.dart';
import 'package:sitesense_mobile/sample.dart';

void main() {
  final fields = <int, String>{
    1: '30000',
    2: '-0.500000',
    3: '650',
    4: '12',
    5: '10000',
    6: '1.200',
    7: '0',
    8: '0',
    9: '0',
    10: 'SAVED',
    11: '4',
    12: '0.800',
  };
  test('UTF-8 sensor text parses negative temperature and wind speed', () {
    final sample = Sample(DateTime.utc(2026), 'node', fields);
    expect(decodeValue([0x30, 0x2e, 0x38, 0x30, 0x30]), '0.800');
    expect(sample.measurement(2), -.5);
    expect(sample.measurement(12), .8);
    expect(sample.measurement(3), 650);
    expect(Sample.fromJson(sample.toJson()).values, fields);
  });
  test('Failed sensor and nonfinite values cannot become chart points', () {
    for (final raw in ['INVALID', 'WAIT', 'OUT_OF_RANGE', 'NaN', 'Infinity']) {
      expect(
        Sample(DateTime.now(), 'node', {...fields, 2: raw}).measurement(2),
        isNull,
      );
    }
    expect(
      Sample(DateTime.now(), 'node', {...fields, 8: '-19'}).measurement(2),
      isNull,
    );
    expect(
      Sample(DateTime.now(), 'node', {...fields, 12: '0'}).measurement(12),
      0,
    );
  });
  test('Rejects a sample that changed during sequential BLE reads', () {
    expect(stableSnapshot('4', '30000', fields, '4', '30000'), isTrue);
    expect(stableSnapshot('3', '20000', fields, '4', '30000'), isFalse);
    expect(stableSnapshot('4', '30000', fields, '4', '40000'), isFalse);
    expect(
      stableSnapshot('4', '30000', {...fields}..remove(12), '4', '30000'),
      isFalse,
    );
    expect(stableSnapshot('WAIT', 'WAIT', fields, 'WAIT', 'WAIT'), isFalse);
  });
  test('CSV preserves all fields, UTC timestamps, and escaped identifiers', () {
    final csv = samplesCsv([
      Sample(DateTime.utc(2026, 10, 28), 'node,"A"', fields),
    ]);
    expect(csv, contains('"2026-10-28T00:00:00.000Z"'));
    expect(csv, contains('"node,""A"""'));
    expect(csv, contains('"-0.500000"'));
    expect(csv.split('\r\n').length, 2);
  });
}
