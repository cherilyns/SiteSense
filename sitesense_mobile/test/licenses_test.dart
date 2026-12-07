import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sitesense_mobile/licenses.dart';
import 'package:sitesense_mobile/main.dart';

void main() {
  testWidgets('Dashboard opens licenses and bundled notices are readable', (
    tester,
  ) async {
    registerSiteSenseLicenses();
    final font = await LicenseRegistry.licenses.firstWhere(
      (entry) => entry.packages.contains('Roboto font'),
    );
    expect(
      font.paragraphs.map((p) => p.text).join('\n'),
      contains('Copyright 2011 Google Inc.'),
    );
    final templates = await LicenseRegistry.licenses.firstWhere(
      (entry) => entry.packages.contains('Flutter application templates'),
    );
    expect(
      templates.paragraphs.map((p) => p.text).join('\n'),
      contains('Redistribution and use in source and binary forms'),
    );
    await tester.pumpWidget(const SiteSenseApp());
    await tester.pump();
    await tester.tap(find.byTooltip('Open-source licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Roboto font'), findsOneWidget);
    expect(find.text('Flutter application templates'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
