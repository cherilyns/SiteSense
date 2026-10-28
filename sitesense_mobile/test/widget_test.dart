import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sitesense_mobile/main.dart';

void main() {
  testWidgets('Phone dashboard starts empty and demo is explicitly labeled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SiteSenseApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Find SiteSense'), findsOneWidget);
    expect(find.text('Waiting for your first sample'), findsOneWidget);
    await tester.tap(find.text('Try demo'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('DEMO · simulated values, not your sensors'),
      findsOneWidget,
    );
    expect(find.textContaining('SIMULATED DATA'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
