import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sitesense_mobile/controller.dart';

void main() {
  test('Phone storage is ignored and demo never becomes SD history', () async {
    SharedPreferences.setMockInitialValues({
      'sitesense_readings_v1': '[{"old":"phone data"}]',
    });
    final controller = SensorController();
    await controller.initialize();
    expect(controller.history, isEmpty);
    await controller.startDemo();
    expect(controller.history.length, 90);
    expect(controller.history.every((s) => s.device == 'DEMO'), isTrue);
    await controller.disconnect();
    expect(controller.history, isEmpty);
    expect(controller.latest, isNull);
    controller.dispose();
  });
}
