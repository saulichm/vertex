import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/active_editors.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

void main() {
  group('editor spoken text', () {
    testWidgets('input appears as a semantics label', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(tester, const CalculatorPage());
      for (final id in ['d1', 'plus', 'd2']) {
        await tester.tap(find.byKey(ValueKey('key:$id')));
        await tester.pump();
      }
      expect(
        tester.getSemantics(find.byType(MathEditorView)),
        matchesSemantics(label: '1 plus 2', isReadOnly: true),
      );
      handle.dispose();
    });
  });

  group('screen reader details', () {
    testWidgets('an empty input says so and offers cursor actions', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(tester, const SizedBox(child: MathEditorView()));
      final node = tester.getSemantics(find.byType(MathEditorView));
      expect(node.label, 'input, empty');
      final data = node.getSemanticsData();
      expect(data.customSemanticsActionIds, hasLength(2));
      handle.dispose();
    });

    testWidgets('a read-only MathView speaks its expression as numbers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final row = (fromLinear('90+1.5') as Ok<MathRow, MathError>).value;
      await pumpVx(tester, Center(child: MathView(row: row)));
      expect(tester.getSemantics(find.byType(MathView)).label, '90 plus 1.5');
      handle.dispose();
    });

    testWidgets('undo: redo is the long-press action, the glyph is not read', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(tester, const CalculatorPage());
      final node = tester.getSemantics(find.text('↶'));
      expect(node.label, 'undo');
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.longPress), isTrue);
      expect(node.hintOverrides?.onLongPressHint, 'redo');
      handle.dispose();
    });

    testWidgets('the active deck tab is reported as selected', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(tester, const CalculatorPage());
      SemanticsNode tab(String id) =>
          tester.getSemantics(find.byKey(ValueKey('tab:$id')));
      expect(tab('std'), isSemantics(label: 'basic', isSelected: true));
      expect(tab('more'), isSemantics(isSelected: false));
      handle.dispose();
    });

    testWidgets('an armed SHIFT changes what the keys say', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(tester, const CalculatorPage());
      await tester.tap(find.byKey(const ValueKey('key:shift')));
      await tester.pump();
      expect(
        tester.getSemantics(find.byKey(const ValueKey('key:sin'))).label,
        'arcsine',
      );
      handle.dispose();
    });

    testWidgets('= is a done key in the definition editor', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(tester, const VertexKeypad.full());
      expect(find.text('='), findsOneWidget);
      await pumpVxFrame(
        tester,
        const VertexKeypad.full(target: EditorTarget.detail),
      );
      expect(find.text('='), findsNothing);
      expect(find.text('✓'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('key:equals'))).label,
        'done',
      );
      handle.dispose();
    });
  });

  group('key spoken labels', () {
    testWidgets('sine, fraction, equals', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(
        tester,
        const CalculatorPage(),
        locale: const Locale('en'),
      );
      for (final entry in {
        'key:equals': 'equals',
        'key:ans': 'last answer',
      }.entries) {
        expect(
          tester.getSemantics(find.byKey(ValueKey(entry.key))),
          matchesSemantics(
            label: entry.value,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
      }
      // The second function is spoken as well and can be reached by a
      // long press.
      expect(
        tester.getSemantics(find.byKey(const ValueKey('key:sin'))),
        matchesSemantics(
          label: 'sine, shift: arcsine',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasLongPressAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('key:frac'))),
        matchesSemantics(
          label: 'fraction, shift: mixed fraction',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasLongPressAction: true,
        ),
      );
      // SHIFT (toolbar) reports its state (toggleable).
      expect(
        tester.getSemantics(find.byKey(const ValueKey('key:shift'))),
        matchesSemantics(
          label: 'shift',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasToggledState: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('sine', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpVxFrame(
        tester,
        const CalculatorPage(),
        locale: const Locale('en'),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('key:sin'))),
        matchesSemantics(
          label: 'sine, shift: arcsine',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasLongPressAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('live region', () {
    testWidgets('commit announces the result, typing does not', (tester) async {
      final announced = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(SystemChannels.accessibility.name, (
            ByteData? message,
          ) async {
            final map = const StandardMessageCodec().decodeMessage(
              message,
            ) as Map<dynamic, dynamic>?;
            if (map?['type'] == 'announce') {
              announced.add(
                (map!['data'] as Map<dynamic, dynamic>)['message'] as String,
              );
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMessageHandler(SystemChannels.accessibility.name, null),
      );
      await tester.pumpWidget(ProviderScope(child: VertexApp()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      for (final id in ['d1', 'plus', 'd2']) {
        await tester.tap(find.byKey(ValueKey('key:$id')));
        await tester.pump();
      }
      // Preview only: no announcement.
      expect(announced, isEmpty);
      await tester.tap(find.byKey(const ValueKey('key:equals')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(announced, ['= 3']);
    });
  });

  group('graph summary', () {
    testWidgets('canvas reports the selection with POIs', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            poiProvider.overrideWithValue(
              AsyncValue.data([
                Poi(type: PoiType.zero, x: -math.sqrt2, y: 0),
                Poi(type: PoiType.zero, x: math.sqrt2, y: 0),
              ]),
            ),
          ],
          child: VertexApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // An area switch needs two pumps: the first processes the tap (the
      // animation starts), the second plays the switch to the end (otherwise
      // the incoming page is at opacity 0 and provides no semantics).
      await tester.tap(find.text('Graph').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction(
            'f',
            MathRow([
              const CharNode('x'),
              SupNode(exponent: MathRow([CharNode('2')])),
              const CharNode('−'),
              const CharNode('2'),
            ]),
          );
      container.read(graphSelectionProvider.notifier).select('f', 0);
      await tester.pump();
      expect(
        tester.getSemantics(find.byKey(const ValueKey('graphCanvasSemantics'))),
        matchesSemantics(label: 'f, zeros at −1.414 and 1.414'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      handle.dispose();
    });
  });
}
