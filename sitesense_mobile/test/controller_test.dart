import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sitesense_mobile/controller.dart';
import 'package:sitesense_mobile/sample.dart';

void main() {
  test(
    'Demo never enters stored sensor history, and saved history survives it',
    () async {
      final sample = Sample(DateTime.utc(2026), 'real-node', {
        1: '10000',
        11: '1',
      });
      SharedPreferences.setMockInitialValues({
        SensorController.storageKey: jsonEncode([sample.toJson()]),
      });
      final controller = SensorController();
      await controller.initialize();
      expect(controller.history.single.device, 'real-node');
      await controller.startDemo();
      expect(controller.demo, isTrue);
      expect(controller.history.length, 90);
      expect(controller.history.every((s) => s.device == 'DEMO'), isTrue);
      await controller.disconnect();
      expect(controller.demo, isFalse);
      expect(controller.history.single.device, 'real-node');
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(SensorController.storageKey),
        isNot(contains('DEMO')),
      );
      controller.dispose();
    },
  );
}
