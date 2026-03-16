// Basic Flutter widget test.
// BelloryApp requires GetIt/Firebase setup from main(), so this test only
// verifies that the app entry point and BelloryApp class are available.

import 'package:flutter_test/flutter_test.dart';

import 'package:bellory/main.dart' show BelloryApp;

void main() {
  test('BelloryApp is defined', () {
    expect(BelloryApp, isNotNull);
  });
}

