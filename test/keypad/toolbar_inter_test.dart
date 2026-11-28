import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/key_toolbar.dart';
import 'package:vertex/keypad/layout_spec.dart';

import '../test_harness.dart';

/// Tab label sizes with the real font (the test font is far wider).
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Inter')
      ..addFont(
        Future.value(
          ByteData.view(
            File('assets/fonts/InterVariable.ttf').readAsBytesSync().buffer,
          ),
        ),
      );
    await loader.load();
  });

  testWidgets('tab labels are not shrunk in a 360 dp wide keypad', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await pumpVx(
      tester,
      Padding(
        // Side margin of the keypad.
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          height: 44,
          child: KeyToolbar(page: DeckPage.std, onPage: (_) {}),
        ),
      ),
    );
    for (final label in ['Basic', 'Bases', 'More']) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.style!.fontSize, greaterThanOrEqualTo(11), reason: label);
    }
  });
}
