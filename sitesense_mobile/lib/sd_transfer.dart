import 'dart:async';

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
