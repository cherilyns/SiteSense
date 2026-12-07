import 'dart:async';
import 'dart:convert';

/// Only selected UTC hours are transferred. Every operation has its own timeout.
Stream<String> readHourlyLines({
  required DateTime from,
  required DateTime to,
  required Future<void> Function(String) write,
  required Future<List<int>> Function() read,
  required bool Function() isCurrent,
  void Function(int completed, int total, int bytes)? onProgress,
  Duration timeout = const Duration(seconds: 10),
}) async* {
  if (!from.isBefore(to)) throw ArgumentError('Invalid history range');
  final first = from.millisecondsSinceEpoch ~/ 3600000;
  final last = (to.millisecondsSinceEpoch - 1) ~/ 3600000;
  for (var hour = first; hour <= last; hour++) {
    if (!isCurrent()) throw StateError('SD download cancelled');
    await write('H$hour').timeout(timeout);
    var offset = 0;
    var pending = '';
    while (isCurrent()) {
      onProgress?.call(hour - first, last - first + 1, offset);
      await write('R$offset').timeout(timeout);
      final bytes = await readSdChunk(
        read,
        isCurrent: isCurrent,
        timeout: timeout,
      );
      if (bytes.isEmpty) break;
      offset += bytes.length;
      pending += ascii.decode(bytes);
      final lines = pending.split('\n');
      pending = lines.removeLast();
      if (pending.length > 512) {
        throw const FormatException('Invalid SD record');
      }
      for (final line in lines) {
        if (!line.startsWith('unix_ms,') && line.trim().isNotEmpty) yield line;
      }
    }
    if (!isCurrent()) throw StateError('SD download cancelled');
    if (pending.trim().isNotEmpty) {
      throw const FormatException('Incomplete final SD record');
    }
    onProgress?.call(hour - first + 1, last - first + 1, offset);
  }
}

/// Wait for an SD worker snapshot. A single 0x01 means pending, never EOF.
Future<List<int>> readSdChunk(
  Future<List<int>> Function() read, {
  required bool Function() isCurrent,
  Duration timeout = const Duration(seconds: 10),
  Duration pollDelay = const Duration(milliseconds: 30),
}) async {
  final timer = Stopwatch()..start();
  while (isCurrent()) {
    final remaining = timeout - timer.elapsed;
    if (remaining <= Duration.zero) throw TimeoutException('SD read timed out');
    final bytes = await read().timeout(remaining);
    if (!isCurrent()) throw StateError('SD download cancelled');
    if (bytes.length != 1 || bytes.single != 1) return bytes;
    await Future<void>.delayed(pollDelay);
  }
  throw StateError('SD download cancelled');
}
