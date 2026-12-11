import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sitesense_mobile/sd_transfer.dart';
import 'package:sitesense_mobile/sample.dart';

void main() {
  test('cancelled transfer sends no requests', () async {
    final commands = <String>[];
    final stream = readHourlyLines(
      from: DateTime.utc(2026, 12, 3),
      to: DateTime.utc(2026, 12, 3, 1),
      write: (command) async {
        commands.add(command);
      },
      read: () async => [],
      isCurrent: () => false,
    );
    await expectLater(stream.toList(), throwsStateError);
    expect(commands, isEmpty);
  });

  test(
    'storage failures propagate instead of looking like missing hours',
    () async {
      final stream = readHourlyLines(
        from: DateTime.utc(2026, 12, 3),
        to: DateTime.utc(2026, 12, 3, 1),
        write: (_) async {},
        read: () async => throw StateError('SD failure'),
        isCurrent: () => true,
      );
      await expectLater(stream.toList(), throwsStateError);
    },
  );

  test(
    'hour selection crosses midnight, skips missing files, joins chunked rows',
    () async {
      final commands = <String>[];
      var hour = 0, offset = 0;
      const header = 'unix_ms,uptime_ms\n';
      final files = {
        498983: ascii.encode('${header}1796338800000,42\n'),
        498985: ascii.encode('${header}1796346000000,43\n'),
      };
      final lines = await readHourlyLines(
        from: DateTime.fromMillisecondsSinceEpoch(
          498983 * 3600000,
          isUtc: true,
        ),
        to: DateTime.fromMillisecondsSinceEpoch(498986 * 3600000, isUtc: true),
        write: (command) async {
          commands.add(command);
          if (command.startsWith('H')) {
            hour = int.parse(command.substring(1));
          } else {
            offset = int.parse(command.substring(1));
          }
        },
        read: () async {
          final bytes = files[hour] ?? <int>[];
          return bytes.sublist(
            min(offset, bytes.length),
            min(offset + 7, bytes.length),
          );
        },
        isCurrent: () => true,
      ).toList();
      expect(lines, ['1796338800000,42', '1796346000000,43']);
      expect(commands.where((s) => s.startsWith('H')), [
        'H498983',
        'H498984',
        'H498985',
      ]);
    },
  );

  final externalDirectory = Platform.environment['HOURLY_TEST_DIR'];
  final directory = externalDirectory ?? 'test/fixtures/hourly';
  test(
    'partitioned CSV uses app reader and reproduces all dated samples',
    () async {
      final root = Directory(directory);
      final manifest = jsonDecode(
        File('${root.path}/manifest.json').readAsStringSync(),
      );
      final hours =
          (manifest['files'] as List)
              .where((f) => f['utc_start'] != null)
              .map((f) => int.parse((f['file'] as String).substring(1, 8)))
              .toList()
            ..sort();
      var offset = 0;
      var bytes = <int>[];
      final samples = <Sample>[];
      await for (final line in readHourlyLines(
        from: DateTime.fromMillisecondsSinceEpoch(
          hours.first * 3600000,
          isUtc: true,
        ),
        to: DateTime.fromMillisecondsSinceEpoch(
          (hours.last + 1) * 3600000,
          isUtc: true,
        ),
        write: (command) async {
          if (command.startsWith('H')) {
            final file = File(
              '${root.path}/H${command.substring(1).padLeft(7, '0')}.CSV',
            );
            bytes = file.existsSync() ? file.readAsBytesSync() : [];
          } else {
            offset = int.parse(command.substring(1));
          }
        },
        read: () async => bytes.sublist(
          min(offset, bytes.length),
          min(offset + 160, bytes.length),
        ),
        isCurrent: () => true,
      )) {
        final sample = parseSdRecord(line, 'TEST');
        expect(sample, isNotNull);
        samples.add(sample!);
      }
      expect(
        samples.length,
        manifest['total_records'] - manifest['undated_records'],
      );
      if (externalDirectory == null) {
        expect(samples.first.time, DateTime.utc(2026, 12, 3, 23, 58));
        expect(samples.last.time, DateTime.utc(2026, 12, 4, 2, 2));
        expect(samples.first.measurement(2), -0.0625);
        expect(samples[1].measurement(3), isNull);
        expect(samples[2].measurement(2), isNull);
        expect(samples.last.measurement(15), 6.5);
      }
    },
  );
}
