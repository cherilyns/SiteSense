import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sitesense_mobile/main.dart';

void main() {
  testWidgets('Dashboard preview renders without layout errors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final fonts = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    tester.view.physicalSize = const Size(430, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const previewKey = ValueKey('preview');
    await tester.pumpWidget(
      const RepaintBoundary(key: previewKey, child: SiteSenseApp()),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Try demo'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    // This is a visual review artifact rather than a pixel-equality assertion:
    // the dashboard intentionally displays the current receive time.
    final binding = tester.binding;
    final bytes = await binding.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(previewKey),
      );
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ImageByteFormat.png);
      return png!.buffer.asUint8List();
    });
    await binding.runAsync(() async {
      await Directory('build').create(recursive: true);
      await File('build/dashboard-preview.png').writeAsBytes(bytes!);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
