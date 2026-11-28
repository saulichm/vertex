import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/math_render/math_view.dart';

import '../design/colors_test.dart' show contrast;
import '../test_harness.dart';

/// Look of the keys: no wrapping, upright function names, deck surface.
void main() {
  Finder deckKey(String id) => find.byKey(ValueKey('key:$id'));

  /// Keypad at 390×844 (compact phone).
  Future<void> pumpPad(WidgetTester tester, {bool dark = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpVx(
      tester,
      Theme(
        data: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        child: const VertexKeypad.full(),
      ),
      locale: const Locale('en'),
    );
  }

  /// Number of lines a text is set in (same top edges = 1 line).
  int lineCount(WidgetTester tester, Finder text) {
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final length = paragraph.text.toPlainText().length;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: length),
    );
    return boxes.map((b) => b.top.round()).toSet().length;
  }

  testWidgets('CONST does not wrap (one line)', (tester) async {
    await pumpPad(tester);
    final label = find.descendant(
      of: deckKey('const'),
      matching: find.text('CONST'),
    );
    expect(label, findsOneWidget);
    expect(lineCount(tester, label), 1);
    expect(tester.widget<Text>(label).maxLines, 1);
  });

  testWidgets('no text label of the Std page wraps', (tester) async {
    await pumpPad(tester);
    for (final spec in stdPage.expand((r) => r)) {
      if (spec.label case TextLabel(:final text)) {
        final label = find.descendant(
          of: deckKey(spec.id),
          matching: find.text(text),
        );
        expect(lineCount(tester, label), 1, reason: spec.id);
      }
    }
  });

  testWidgets('function names are upright (inverse functions too)', (
    tester,
  ) async {
    await pumpPad(tester);
    // Main and second function (`sin⁻¹` golden above `sin`).
    for (final id in ['sin', 'cos', 'tan']) {
      final texts = tester.widgetList<Text>(
        find.descendant(of: deckKey(id), matching: find.byType(Text)),
      );
      expect(texts, hasLength(2), reason: id);
      for (final text in texts) {
        expect(text.style?.fontStyle, isNot(FontStyle.italic), reason: id);
      }
    }
    expect(find.text('sin⁻¹'), findsOneWidget);
  });

  testWidgets('fraction key: labels touch neither the edge nor each other', (
    tester,
  ) async {
    await pumpPad(tester);
    final key = deckKey('frac');
    final views = find.descendant(of: key, matching: find.byType(MathView));
    expect(views, findsNWidgets(2));
    final rects = [tester.getRect(views.at(0)), tester.getRect(views.at(1))]
      ..sort((a, b) => a.top.compareTo(b.top));
    final (secondary, main) = (rects[0], rects[1]);
    final keyRect = tester.getRect(key);
    expect(secondary.top - keyRect.top, greaterThanOrEqualTo(1.5));
    expect(main.top - secondary.bottom, greaterThanOrEqualTo(1));
    expect(keyRect.bottom - main.bottom, greaterThanOrEqualTo(1.5));
  });

  test('function labels are not marked italic (only x/y)', () {
    for (final spec in [...withShifted(stdPage), ...withShifted(morePage)]) {
      if (spec.label case TextLabel(:final italic)) {
        expect(italic, spec.id == 'x' || spec.id == 'y', reason: spec.id);
      }
    }
  });

  testWidgets('no second-function label wraps', (tester) async {
    await pumpPad(tester);
    for (final spec in stdPage.expand((r) => r)) {
      if (spec.shifted?.label case TextLabel(:final text)) {
        final label = find.descendant(
          of: deckKey(spec.id),
          matching: find.text(text),
        );
        expect(label, findsOneWidget, reason: spec.id);
        expect(lineCount(tester, label), 1, reason: spec.id);
      }
    }
  });

  for (final dark in [false, true]) {
    final colors = dark ? VxColors.dark : VxColors.light;
    final theme = dark ? 'dunkel' : 'hell';

    for (final page in [DeckPage.std, DeckPage.more]) {
      testWidgets(
        'SHIFT enlarges the second functions without filling the keys or '
        'bolding their labels ($theme, ${page.name})',
        (tester) async {
          await pumpPad(tester, dark: dark);
          if (page == DeckPage.more) {
            await tester.tap(find.byKey(const ValueKey('tab:more')));
            await tester.pumpAndSettle();
          }
          final specs = (page == DeckPage.std ? stdPage : morePage)
              .expand((row) => row)
              .toList();
          Finder label(KeySpec spec, KeyLabel label) => find.descendant(
            of: deckKey(spec.id),
            matching: switch (label) {
              TextLabel(:final text) => find.text(text),
              MathLabel(:final row) => find.byWidgetPredicate(
                (widget) => widget is MathView && widget.row == row,
              ),
            },
          );
          Color? fill(String id) =>
              (tester
                          .widget<AnimatedContainer>(
                            find.descendant(
                              of: deckKey(id),
                              matching: find.byType(AnimatedContainer),
                            ),
                          )
                          .decoration!
                      as BoxDecoration)
                  .color;
          double fontSize(Finder finder) => switch (tester.widget(finder)) {
            Text(:final style) => style!.fontSize!,
            MathView(:final fontSize) => fontSize,
            _ => throw StateError('No key label'),
          };
          final secondarySizes = {
            for (final spec in specs)
              spec.id: fontSize(label(spec, spec.shifted!.label)),
          };
          final secondaryWeights = {
            for (final spec in specs)
              if (spec.shifted!.label is TextLabel)
                spec.id: tester
                    .widget<Text>(label(spec, spec.shifted!.label))
                    .style!
                    .fontWeight,
          };
          final mainSizes = {
            for (final spec in specs)
              spec.id: fontSize(label(spec, spec.label)),
          };
          final keyRects = {
            for (final spec in specs) spec.id: tester.getRect(deckKey(spec.id)),
          };
          await tester.tap(deckKey('shift'));
          await tester.pumpAndSettle();
          // Only the SHIFT key itself is filled.
          expect(fill('shift'), colors.keyShift);
          for (final spec in specs) {
            final activeLabel = label(spec, spec.shifted!.label);
            expect(fill(spec.id), colors.deckKey, reason: spec.id);
            expect(
              fontSize(activeLabel),
              greaterThan(secondarySizes[spec.id]! + 1),
              reason: '${spec.id}: active function larger',
            );
            expect(
              fontSize(label(spec, spec.label)),
              lessThan(mainSizes[spec.id]! - 1),
              reason: '${spec.id}: main function steps back',
            );
            expect(tester.getRect(deckKey(spec.id)), keyRects[spec.id]);
            // Golden as before, and of the same weight as when SHIFT is
            // off: text labels do not turn bold next to painted ones.
            switch (spec.shifted!.label) {
              case TextLabel():
                final style = tester.widget<Text>(activeLabel).style!;
                expect(style.color, colors.keyShift, reason: spec.id);
                expect(style.fontWeight, secondaryWeights[spec.id]);
              case MathLabel():
                final math = tester.widget<MathView>(activeLabel);
                expect(math.textColor, colors.keyShift);
                expect(math.secondaryColor, colors.keyShift);
                expect(math.tertiaryColor, colors.keyShift);
            }
          }
          expect(fill('d7'), colors.keyDigit);
          expect(
            contrast(colors.bg, colors.keyShift),
            greaterThanOrEqualTo(4.5),
          );
          await tester.tap(deckKey('shift'));
          await tester.pumpAndSettle();
          for (final spec in specs) {
            expect(fill(spec.id), colors.deckKey);
            expect(
              fontSize(label(spec, spec.shifted!.label)),
              closeTo(secondarySizes[spec.id]!, 0.01),
            );
          }
        },
      );
    }

    testWidgets('deck keys have their own surface ($theme)', (tester) async {
      await pumpPad(tester, dark: dark);
      for (final id in ['sin', 'ln', 'const']) {
        final box = tester.widget<AnimatedContainer>(
          find.descendant(
            of: deckKey(id),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final fill = (box.decoration! as BoxDecoration).color;
        expect(fill, colors.deckKey, reason: id);
      }
    });

    test('surface hierarchy digit/operator/deck ($theme)', () {
      // Operators stand out from digits at least as much as in the
      // light theme before the adjustment (FFFFFF/EAEAE7 = 1.21:1).
      expect(
        contrast(colors.keyDigit, colors.keyOp),
        greaterThanOrEqualTo(1.25),
      );
      // Deck visible against the background but quieter than operators.
      final deckToBg = contrast(colors.deckKey, colors.bg);
      expect(deckToBg, greaterThan(1.05));
      expect(deckToBg, lessThan(contrast(colors.keyOp, colors.bg)));
      expect(colors.deckKey, isNot(colors.keyDigit));
    });

    test(
      'second-function gold ≥ 4.5:1 on the deck, ≥ 3:1 pressed ($theme)',
      () {
        expect(
          contrast(colors.keyShift, colors.deckKey),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(colors.keyShift, colors.keyPressed),
          greaterThanOrEqualTo(3.0),
        );
      },
    );

    test('slot placeholders in keys ≥ 3:1 ($theme)', () {
      for (final surface in [colors.keyDigit, colors.keyOp, colors.deckKey]) {
        expect(
          contrast(colors.keyPlaceholder, surface),
          greaterThanOrEqualTo(3.0),
          reason: '$surface',
        );
      }
    });
  }
}
