// The images were rendered on Linux. Text is rasterized differently on
// macOS, so builds there leave this file out (`--exclude-tags golden`).
@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex_math/vertex_math.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/math_render/layout.dart';
import 'package:vertex/math_render/math_style.dart';
import 'package:vertex/math_render/math_view.dart';

/// M3: goldens for all node types (concept 10.15), light and dark.
///
/// Generate with `flutter test --update-goldens`.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final regular = File('assets/fonts/InterVariable.ttf').readAsBytesSync();
    final italic = File('assets/fonts/InterVariable-Italic.ttf')
        .readAsBytesSync();
    final loader = FontLoader('Inter')
      ..addFont(Future.value(ByteData.view(regular.buffer)))
      ..addFont(Future.value(ByteData.view(italic.buffer)));
    await loader.load();
  });

  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  MathRow rowOf(String linear) {
    final parsed = fromLinear(linear);
    expect(parsed, isA<Ok<MathRow, MathError>>(), reason: '$parsed');
    return (parsed as Ok<MathRow, MathError>).value;
  }

  Future<void> pumpMath(
    WidgetTester tester,
    MathRow row, {
    required bool dark,
    EditorPath? activeSlot,
    bool preferFractions = false,
    Cursor? cursor,
    EditorPath? markedStructure,
  }) async {
    tester.view.physicalSize = const Size(800, 240);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final colors = dark ? VxColors.dark : VxColors.light;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: dark ? Brightness.dark : Brightness.light,
          scaffoldBackgroundColor: colors.bg,
        ),
        home: Scaffold(
          body: Center(
            child: MathView(
              row: row,
              fontSize: 32,
              decimalSeparator: ',',
              preferFractions: preferFractions,
              activeSlot: activeSlot,
              cursor: cursor,
              showCaret: cursor != null,
              markedStructure: markedStructure,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> check(
    WidgetTester tester,
    String name,
    MathRow row, {
    EditorPath? activeSlot,
    bool preferFractions = false,
    Cursor? cursor,
    EditorPath? markedStructure,
  }) async {
    await pumpMath(
      tester,
      row,
      dark: false,
      activeSlot: activeSlot,
      preferFractions: preferFractions,
      cursor: cursor,
      markedStructure: markedStructure,
    );
    await expectLater(
      find.byType(MathView),
      matchesGoldenFile('goldens/${name}_light.png'),
    );
    await pumpMath(
      tester,
      row,
      dark: true,
      activeSlot: activeSlot,
      preferFractions: preferFractions,
      cursor: cursor,
      markedStructure: markedStructure,
    );
    await expectLater(
      find.byType(MathView),
      matchesGoldenFile('goldens/${name}_dark.png'),
    );
  }

  MathRow placeholderRow() => MathRow([
    FractionNode(numerator: MathRow([]), denominator: MathRow([])),
    ...chars('+x').nodes,
    SupNode(exponent: MathRow([])),
    ...chars('+').nodes,
    FuncNode(function: const BuiltinRef('sin'), args: [MathRow([])]),
  ]);

  testWidgets('golden characters and operators', (tester) async {
    // Hand-built: linear glyphs including `÷` (the parser would give a fraction).
    await check(tester, 'chars_ops', chars('12+34−5×x÷y'));
  });

  testWidgets('golden unary and implicit', (tester) async {
    await check(tester, 'unary_implicit', rowOf('−x+2×−3+2y'));
  });

  testWidgets('golden fraction', (tester) async {
    await check(tester, 'fraction', rowOf('(1+2)/(x−1)'));
  });

  testWidgets('golden nested fraction', (tester) async {
    await check(tester, 'fraction_nested', rowOf('1+2/(3+4/5)'));
  });

  testWidgets('golden superscript', (tester) async {
    await check(tester, 'sup', rowOf('x^2+e^x'));
  });

  testWidgets('golden root', (tester) async {
    await check(tester, 'root', rowOf('sqrt(2)+root(3,8)'));
  });

  test('one line of Inter text keeps font glyph parentheses', () {
    const style = MathStyle(
      em: 32,
      text: Color(0xFF000000),
      secondary: Color(0xFF111111),
      tertiary: Color(0xFF222222),
      signal: Color(0xFF333333),
      chipBackground: Color(0xFF444444),
    );
    FreeBox box(MathRow row) =>
        layout(row, style).box.children[0].box as FreeBox;
    final paren = box(MathRow([ParenNode(content: chars('x'))]));
    expect(paren.children[0].box, isA<TextBox>());
    expect(paren.children[2].box, isA<TextBox>());
    final abs = box(MathRow([AbsNode(content: chars('x'))]));
    expect(abs.children[0].box, isA<TextBox>());
    final func = box(
      MathRow([
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
      ]),
    );
    expect((func.children.last.box as FreeBox).children[0].box, isA<TextBox>());
    final tall = box(
      MathRow([
        ParenNode(
          content: MathRow([
            FractionNode(numerator: chars('a'), denominator: chars('b')),
          ]),
        ),
      ]),
    );
    expect(tall.children[0].box, isA<StretchParenBox>());
  });

  testWidgets('golden small parentheses', (tester) async {
    await check(tester, 'paren_small', rowOf('(a+b)×(c−d)'));
  });

  testWidgets('golden tall parentheses', (tester) async {
    // Hand-built: astToRow would correctly drop redundant parentheses.
    final row = MathRow([
      ParenNode(
        content: MathRow([
          FractionNode(numerator: chars('a+b'), denominator: chars('c+d')),
        ]),
      ),
    ]);
    await check(tester, 'paren_tall', row);
  });

  testWidgets('golden absolute value', (tester) async {
    await check(tester, 'abs', rowOf('abs(x−1)+abs(a)'));
  });

  testWidgets('golden functions', (tester) async {
    await check(tester, 'func', rowOf('sin(x)+log_b(2,10)+nCr(5,2)'));
  });

  testWidgets('golden SciExp', (tester) async {
    final row = MathRow([
      ...chars('1.5').nodes,
      SciExpNode(exponent: chars('3')),
      ...chars('+2').nodes,
      SciExpNode(exponent: chars('−7')),
    ]);
    await check(tester, 'sciexp', row);
  });

  testWidgets('golden chips', (tester) async {
    final row = MathRow([
      ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ...chars('+').nodes,
      ValueChipNode(value: RealValue(0.5)),
      ...chars('+').nodes,
      ValueChipNode(value: RationalValue(BigInt.from(1234567), BigInt.one)),
    ]);
    await check(tester, 'chip', row);
  });

  testWidgets('golden fraction chip', (tester) async {
    final row = MathRow([
      ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ...chars('+').nodes,
      ValueChipNode(value: RationalValue(BigInt.from(-7), BigInt.from(12))),
    ]);
    await check(tester, 'chip_fraction', row, preferFractions: true);
  });

  testWidgets('golden placeholder', (tester) async {
    await check(tester, 'placeholder', placeholderRow());
  });

  testWidgets('golden active placeholder', (tester) async {
    await check(
      tester,
      'placeholder_active',
      placeholderRow(),
      activeSlot: EditorPath([PathStep(0, 0)]),
    );
  });

  testWidgets('golden ghost parenthesis', (tester) async {
    final row = MathRow([
      ParenNode(content: MathRow([])),
      ...chars('+').nodes,
      ParenNode(content: chars('x')),
    ]);
    await check(tester, 'ghost', row);
  });

  testWidgets('golden assignment', (tester) async {
    await check(tester, 'assign', rowOf('f(x):=x^2+1'));
  });

  testWidgets('golden hero', (tester) async {
    await check(tester, 'hero', rowOf('(1+sqrt(x^2+1))/(2*pi)−3×10^−2'));
  });

  testWidgets('golden caret in text', (tester) async {
    await check(
      tester,
      'caret_text',
      chars('12+34'),
      cursor: Cursor(EditorPath(), 2),
    );
  });

  testWidgets('golden caret in an empty slot', (tester) async {
    final slot = EditorPath([PathStep(0, 1)]);
    final row = MathRow([
      FractionNode(numerator: chars('1'), denominator: MathRow()),
    ]);
    await check(
      tester,
      'caret_slot',
      row,
      activeSlot: slot,
      cursor: Cursor(slot, 0),
    );
  });

  testWidgets('golden marked structure', (tester) async {
    final slot = EditorPath([PathStep(2, 0)]);
    final row = MathRow([
      ...chars('1+').nodes,
      FractionNode(numerator: chars('1'), denominator: chars('2')),
    ]);
    await check(
      tester,
      'marked',
      row,
      cursor: Cursor(slot, 0),
      markedStructure: slot,
    );
  });
}
