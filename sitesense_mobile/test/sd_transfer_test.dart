import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sitesense_mobile/sd_transfer.dart';

void main() {
  test('Pending reads wait for data without advancing the download', () async {
    var reads = 0;
    final chunk = await readSdChunk(
      () async => ++reads < 3 ? [1] : [48, 44, 49, 10],
      isCurrent: () => true,
      pollDelay: Duration.zero,
    );
    expect(reads, 3);
    expect(chunk, [48, 44, 49, 10]);
  });
  test(
    'Empty is EOF and works with firmware that returns data immediately',
    () async {
      expect(await readSdChunk(() async => [], isCurrent: () => true), isEmpty);
      expect(await readSdChunk(() async => [48], isCurrent: () => true), [48]);
    },
  );
  test('Storage errors propagate rather than looking like EOF', () async {
    await expectLater(
      readSdChunk(
        () async => throw StateError('SD failed'),
        isCurrent: () => true,
      ),
      throwsStateError,
    );
  });
  test('Disconnect cancels polling and never returns a stale chunk', () async {
    var current = true;
    await expectLater(
      readSdChunk(() async {
        current = false;
        return [48];
      }, isCurrent: () => current),
      throwsStateError,
    );
  });
  test('Pending transfer has a bounded timeout', () async {
    await expectLater(
      readSdChunk(
        () async => [1],
        isCurrent: () => true,
        timeout: const Duration(milliseconds: 10),
        pollDelay: const Duration(milliseconds: 20),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });
}
