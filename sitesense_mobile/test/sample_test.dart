import 'package:flutter_test/flutter_test.dart';
import 'package:sitesense_mobile/sample.dart';

void main() {
  test('Voltage history maps V and independent error statuses', () {
    final s = parseSdRecord(
      '1793404800000,60000,650,25,0,0,0,60000,0,0,0,20.040,7.400,0,0',
      'node',
    )!;
    expect(s.measurement(14), 20.04);
    expect(s.measurement(15), 7.4);
    final failed = parseSdRecord(
      '1793404800000,60000,650,25,0,0,0,60000,0,0,0,,6.400,-5,0',
      'node',
    )!;
    expect(failed.measurement(14), isNull);
    expect(failed.measurement(15), 6.4);
  });
  test('SD CSV maps the saved timestamp, statuses and all sensor fields', () {
    final sample = parseSdRecord(
      '1793404800000,60000,650,-0.062500,0,0,25,60000,0.417,0.278,0',
      'node',
    )!;
    expect(sample.time.millisecondsSinceEpoch, 1793404800000);
    expect(sample.time.isUtc, isTrue);
    expect(sample.uptime, 60000);
    expect(sample.measurement(2), -0.0625);
    expect(sample.measurement(3), 650);
    expect(sample.measurement(12), 0.278);
    expect(sample.values[4], '25');
    expect(sample.values[5], '60000');
    expect(parseSdRecord('0,1000,,,0,-19,,,,,-19', 'node'), isNull);
    final failed = parseSdRecord(
      '1793404800000,60000,,,-5,-19,,,,,-19',
      'node',
    )!;
    expect(failed.measurement(2), isNull);
    expect(failed.measurement(12), isNull);
    expect(() => parseSdRecord('broken', 'node'), throwsFormatException);
  });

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
    14: '20.040',
    15: '6.400',
    16: '0',
    17: '0',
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
