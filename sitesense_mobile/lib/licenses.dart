import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool _registered = false;

/// Flutter registers package licenses automatically. Add the bundled font and
/// generated application templates, which are also redistributed by this app.
void registerSiteSenseLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Roboto font'],
      'Copyright 2011 Google Inc. All Rights Reserved.\n\n'
      '${await rootBundle.loadString('assets/fonts/LICENSE.txt')}',
    );
    yield LicenseEntryWithLineBreaks(const [
      'Flutter application templates',
    ], await rootBundle.loadString('assets/licenses/FLUTTER.txt'));
  });
}
