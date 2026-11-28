import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/math_render/layout.dart';
import 'package:vertex/math_render/math_style.dart';
import 'package:vertex_math/vertex_math.dart';

/// M3: layout relations (exact arithmetic, font independent).
void main() {
  const em = 32.0;
  const style = MathStyle(
    em: em,
    text: Color(0xFFF1F2F4),
    secondary: Color(0xFF9AA0A9),
    tertiary: Color(0xFF5D636C),
    signal: Color(0xFF8B9BFF),
    chipBackground: Color(0xFF22252A),
  );

  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  RowLayout lay(MathRow row, {EditorPath? activeSlot}) =>
      layout(row, style, activeSlot: activeSlot);

  TextBox textOf(LayoutBox box) => box as TextBox;

  group('gaps and spacing', () {
    test('binary operators have 0.22 em on both sides', () {
      final box = lay(chars('a+b')).box;
      final a = textOf(box.children[0].box);
      final op = textOf(box.children[1].box);
      final b = textOf(box.children[2].box);
      expect(
        box.width,
        closeTo(a.width + op.width + b.width + 2 * 0.22 * em, 1e-9),
      );
      expect(box.cursorX[1], closeTo(a.width + 0.22 * em, 1e-9));
    });

    test('unary minus is tight', () {
      final box = lay(chars('−x')).box;
      final minus = textOf(box.children[0].box);
      final x = textOf(box.children[1].box);
      expect(box.width, closeTo(minus.width + x.width, 1e-9));
    });

    test('unary after binary: the space belongs to the binary operator', () {
      // `2+−x`: gaps around the binary `+`, unary `−` tight.
      final box = lay(chars('2+−x')).box;
      final widths = [for (final c in box.children) (c.box as TextBox).width];
      expect(
        box.width,
        closeTo(
          widths[0] + 0.22 * em + widths[1] + 0.22 * em + widths[2] + widths[3],
          1e-9,
        ),
      );
      // `+−x`: a leading `+` is unary as well → completely tight.
      final tight = lay(chars('+−x')).box;
      final tightWidths = [
        for (final c in tight.children) (c.box as TextBox).width,
      ];
      expect(
        tight.width,
        closeTo(tightWidths[0] + tightWidths[1] + tightWidths[2], 1e-9),
      );
    });

    test('implicit multiplication has 0.06 em', () {
      final box = lay(chars('2x')).box;
      final two = textOf(box.children[0].box);
      final x = textOf(box.children[1].box);
      expect(box.width, closeTo(two.width + x.width + 0.06 * em, 1e-9));
    });

    test('a digit after a chip has 0.15 em', () {
      final row = MathRow([
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.one)),
        CharNode('2'),
      ]);
      final box = lay(row).box;
      expect(
        box.width,
        closeTo(
          box.children[0].box.width + box.children[1].box.width + 0.15 * em,
          1e-9,
        ),
      );
    });

    test('Sup and postfix bind tightly', () {
      final row = MathRow([...chars('x').nodes, SupNode(exponent: chars('2'))]);
      final box = lay(row).box;
      expect(box.children[1].dx, closeTo(box.children[0].box.width, 1e-9));
      final pct = MathRow([
        ...chars('5').nodes,
        SymbolNode(SymbolKind.percent),
      ]);
      final pctBox = lay(pct).box;
      expect(
        pctBox.children[1].dx,
        closeTo(pctBox.children[0].box.width, 1e-9),
      );
    });
  });

  group('styles', () {
    test('digits tabular upright, variables italic', () {
      final box = lay(chars('2x')).box;
      final two = textOf(box.children[0].box);
      expect(two.tabular, isTrue);
      expect(two.italic, isFalse);
      final x = textOf(box.children[1].box);
      expect(x.tabular, isFalse);
      expect(x.italic, isTrue);
    });

    test('constants are upright', () {
      final row = MathRow([
        SymbolNode(SymbolKind.pi),
        SymbolNode(SymbolKind.e),
      ]);
      final box = lay(row).box;
      expect((box.children[0].box as TextBox).italic, isFalse);
      expect((box.children[1].box as TextBox).italic, isFalse);
    });
  });

  group('fraction', () {
    MathRow frac12() =>
        MathRow([FractionNode(numerator: chars('1'), denominator: chars('2'))]);

    test('bar on the axis, overhang 0.15 em', () {
      final box = lay(frac12()).box.children[0].box as FreeBox;
      final bar = box.children[1];
      expect(bar.box, isA<HRuleBox>());
      expect(bar.dy, closeTo(box.ascent - 0.28 * em - 0.06 * em / 2, 1e-9));
      final num = box.children[0].box;
      final den = box.children[2].box;
      final contentW = num.width > den.width ? num.width : den.width;
      expect(box.width, closeTo(contentW + 2 * 0.15 * em, 1e-9));
    });

    test('numerator/denominator centered', () {
      final row = MathRow([
        FractionNode(numerator: chars('12'), denominator: chars('3')),
      ]);
      final box = lay(row).box.children[0].box as FreeBox;
      final num = box.children[0];
      final den = box.children[2];
      expect(num.dx, closeTo((box.width - num.box.width) / 2, 1e-9));
      expect(den.dx, closeTo((box.width - den.box.width) / 2, 1e-9));
    });

    test('nested fractions 80 %, minimum 60 %', () {
      // Numerator digit of the inner fraction (resolve the rows in between).
      TextBox innerNumOf(MathRow row) {
        final outer = lay(row).box.children[0].box as FreeBox;
        final numRow = outer.children[0].box as RowBox;
        final inner = numRow.children[0].box as FreeBox;
        final innerNumRow = inner.children[0].box as RowBox;
        return innerNumRow.children[0].box as TextBox;
      }

      final l1 = MathRow([
        FractionNode(
          numerator: MathRow([
            FractionNode(numerator: chars('1'), denominator: chars('2')),
          ]),
          denominator: chars('3'),
        ),
      ]);
      expect(innerNumOf(l1).fontSize, closeTo(0.8 * em, 1e-9));
      final l3 = MathRow([
        FractionNode(
          numerator: MathRow([
            FractionNode(
              numerator: MathRow([
                FractionNode(numerator: chars('1'), denominator: chars('2')),
              ]),
              denominator: chars('3'),
            ),
          ]),
          denominator: chars('4'),
        ),
      ]);
      TextBox deepDigit(MathRow row, int levels) {
        LayoutBox box = lay(row).box.children[0].box;
        for (var i = 1; i < levels; i++) {
          final frac = box as FreeBox;
          final numRow = frac.children[0].box as RowBox;
          box = numRow.children[0].box;
        }
        final inner = box as FreeBox;
        final digitRow = inner.children[0].box as RowBox;
        return digitRow.children[0].box as TextBox;
      }

      // Three levels: 0.8² = 0.64 (not clamped yet).
      expect(deepDigit(l3, 3).fontSize, closeTo(0.64 * em, 1e-9));
      // Four levels: 0.8³ = 0.512 → clamped to 0.6.
      final l4 = MathRow([
        FractionNode(numerator: l3, denominator: chars('5')),
      ]);
      expect(deepDigit(l4, 4).fontSize, closeTo(0.6 * em, 1e-9));
    });
  });

  group('superscript', () {
    test('exponent 70 %, raise 0.45 em, minimum 55 %', () {
      final row = MathRow([...chars('x').nodes, SupNode(exponent: chars('2'))]);
      final sup = lay(row).box.children[1].box as FreeBox;
      final expRow = sup.children[0].box as RowBox;
      final exp = expRow.children[0].box as TextBox;
      expect(exp.fontSize, closeTo(0.7 * em, 1e-9));
      expect(sup.ascent, closeTo(0.45 * em + expRow.ascent, 1e-9));
      // Nested: 0.7² = 0.49 → clamped to 0.55.
      final nested = MathRow([
        ...chars('x').nodes,
        SupNode(
          exponent: MathRow([
            ...chars('y').nodes,
            SupNode(exponent: chars('2')),
          ]),
        ),
      ]);
      final outer = lay(nested).box.children[1].box as FreeBox;
      final innerRow = outer.children[0].box as RowBox;
      final innerSup = innerRow.children[1].box as FreeBox;
      final innerExpRow = innerSup.children[0].box as RowBox;
      final innerExp = innerExpRow.children[0].box as TextBox;
      expect(innerExp.fontSize, closeTo(0.55 * em, 1e-9));
    });
  });

  group('small scripts', () {
    test('nested root indices and log bases stop at the minimum scale', () {
      double innermostSize(LayoutBox box) {
        var smallest = double.infinity;
        void visit(LayoutBox b) {
          switch (b) {
            case TextBox(:final fontSize, :final text):
              if (text == '7' && fontSize < smallest) smallest = fontSize;
            case RowBox(:final children):
              for (final c in children) {
                visit(c.box);
              }
            case FreeBox(:final children):
              for (final c in children) {
                visit(c.box);
              }
            default:
          }
        }

        visit(box);
        return smallest;
      }

      final roots = MathRow([
        RootNode(
          index: MathRow([RootNode(index: chars('7'), radicand: chars('2'))]),
          radicand: chars('2'),
        ),
      ]);
      expect(
        innermostSize(lay(roots).box),
        closeTo(MathMetrics.supMinScale * em, 1e-9),
      );
      final logs = MathRow([
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: MathRow([
            FuncNode(
              function: const BuiltinRef('log_base'),
              base: MathRow([
                FuncNode(
                  function: const BuiltinRef('log_base'),
                  base: chars('7'),
                  args: [chars('2')],
                ),
              ]),
              args: [chars('2')],
            ),
          ]),
          args: [chars('2')],
        ),
      ]);
      expect(
        innermostSize(lay(logs).box),
        closeTo(MathMetrics.supMinScale * em, 1e-9),
      );
    });
  });

  group('parentheses', () {
    test('small content: font glyphs in the secondary color', () {
      final row = MathRow([ParenNode(content: chars('x'))]);
      final paren = lay(row).box.children[0].box as FreeBox;
      final open = paren.children[0].box as TextBox;
      final close = paren.children[2].box as TextBox;
      expect(open.text, '(');
      expect(close.text, ')');
      expect(open.color, style.secondary);
      expect(close.color, style.secondary);
    });

    test(
      'empty parenthesis: ghost closing parenthesis in the tertiary color',
      () {
        final row = MathRow([ParenNode(content: MathRow([]))]);
        final paren = lay(row).box.children[0].box as FreeBox;
        final close = paren.children[2].box as TextBox;
        expect(close.color, style.tertiary);
        expect(paren.children[1].box, isA<PlaceholderBox>());
      },
    );

    test('tall content: painted parentheses', () {
      final row = MathRow([
        ParenNode(
          content: MathRow([
            FractionNode(numerator: chars('a'), denominator: chars('b')),
          ]),
        ),
      ]);
      final paren = lay(row).box.children[0].box as FreeBox;
      expect(paren.children[0].box, isA<StretchParenBox>());
      expect(paren.children[2].box, isA<StretchParenBox>());
      final open = paren.children[0].box as StretchParenBox;
      expect(open.left, isTrue);
    });
  });

  group('placeholder', () {
    test('0.55 × 0.75 em, centered on the axis', () {
      final row = MathRow([
        FractionNode(numerator: MathRow([]), denominator: chars('1')),
      ]);
      final frac = lay(row).box.children[0].box as FreeBox;
      final ph = frac.children[0].box as PlaceholderBox;
      expect(ph.width, closeTo(0.55 * em, 1e-9));
      expect(ph.height, closeTo(0.75 * em, 1e-9));
      expect(ph.ascent, closeTo(0.375 * em + 0.28 * em, 1e-9));
      expect(ph.descent, closeTo(0.375 * em - 0.28 * em, 1e-9));
      expect(ph.border, style.tertiary);
      expect(ph.active, isFalse);
    });

    test('active slot: signal frame', () {
      final slot = EditorPath([PathStep(0, 0)]);
      final row = MathRow([
        FractionNode(numerator: MathRow([]), denominator: chars('1')),
      ]);
      final frac = lay(row, activeSlot: slot).box.children[0].box as FreeBox;
      final ph = frac.children[0].box as PlaceholderBox;
      expect(ph.border, style.signal);
      expect(ph.active, isTrue);
    });
  });

  group('functions', () {
    test('name 0.95 em upright in the function color', () {
      final row = MathRow([
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
      ]);
      final func = lay(row).box.children[0].box as FreeBox;
      final name = func.children[0].box as TextBox;
      expect(name.text, 'sin');
      expect(name.fontSize, closeTo(0.95 * em, 1e-9));
      expect(name.italic, isFalse);
      expect(name.color, style.functionName);
    });

    test('log base as a subscript 70 %, drop 0.25 em', () {
      final row = MathRow([
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('2'),
          args: [chars('x')],
        ),
      ]);
      final func = lay(row).box.children[0].box as FreeBox;
      final baseChild = func.children[1];
      final baseRow = baseChild.box as RowBox;
      final digit = baseRow.children[0].box as TextBox;
      expect(digit.fontSize, closeTo(0.7 * em, 1e-9));
      expect(
        baseChild.dy,
        closeTo(func.ascent + 0.25 * em - baseRow.ascent, 1e-9),
      );
    });
  });

  group('symbols', () {
    test('≔ composed from `:` and `=`', () {
      final row = MathRow([SymbolNode(SymbolKind.assign)]);
      final box = lay(row).box.children[0].box as FreeBox;
      expect((box.children[0].box as TextBox).text, ':');
      expect((box.children[1].box as TextBox).text, '=');
    });
  });

  group('chips', () {
    test('capsule with radius, content 90 %', () {
      final row = MathRow([
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(2))),
      ]);
      final chip = lay(row).box.children[0].box as FreeBox;
      final bg = chip.children[0].box as ChipBgBox;
      expect(bg.radius, closeTo(0.25 * em, 1e-9));
      expect(bg.background, style.chipBackground);
      final content = chip.children[1].box;
      expect(content, isA<TextBox>());
      expect((content as TextBox).fontSize, closeTo(0.9 * em, 1e-9));
    });

    test('fraction chip with preferFractions', () {
      const fracStyle = MathStyle(
        em: em,
        text: Color(0xFFF1F2F4),
        secondary: Color(0xFF9AA0A9),
        tertiary: Color(0xFF5D636C),
        signal: Color(0xFF8B9BFF),
        chipBackground: Color(0xFF22252A),
        preferFractions: true,
      );
      final row = MathRow([
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ]);
      final chip = layout(row, fracStyle).box.children[0].box as FreeBox;
      final content = chip.children[1].box;
      expect(content, isA<FreeBox>());
      final frac = content as FreeBox;
      expect(frac.children[1].box, isA<HRuleBox>());
      // Still atomic (no slot anchors).
      expect(layout(row, fracStyle).anchors.length, 2);
    });

    group('number format', () {
      MathStyle styleWith({
        String separator = '.',
        NumberFormatMode mode = NumberFormatMode.auto,
        int digits = 6,
        bool grouping = true,
      }) => MathStyle(
        em: em,
        text: const Color(0xFFF1F2F4),
        secondary: const Color(0xFF9AA0A9),
        tertiary: const Color(0xFF5D636C),
        signal: const Color(0xFF8B9BFF),
        chipBackground: const Color(0xFF22252A),
        decimalSeparator: separator,
        formatMode: mode,
        formatDigits: digits,
        digitGrouping: grouping,
      );

      List<String> texts(LayoutBox box) => switch (box) {
        TextBox(:final text) => [text],
        RowBox(:final children) => [for (final c in children) ...texts(c.box)],
        FreeBox(:final children) => [for (final c in children) ...texts(c.box)],
        _ => const [],
      };

      /// Text runs of the content of a chip for [value].
      List<String> chip(MathStyle style, Value value) {
        final box =
            layout(
                  MathRow([ValueChipNode(value: value)]),
                  style,
                ).box.children[0].box
                as FreeBox;
        return texts(box.children[1].box);
      }

      final threeHalves = RationalValue(BigInt.from(3), BigInt.from(2));

      test('separator', () {
        expect(chip(styleWith(), threeHalves), ['1.5']);
        expect(chip(styleWith(separator: ','), threeHalves), ['1,5']);
      });

      test('Fix shows the set number of decimal places', () {
        expect(
          chip(
            styleWith(separator: ',', mode: NumberFormatMode.fix, digits: 2),
            threeHalves,
          ),
          ['1,50'],
        );
      });

      test('Sci shows the mantissa and the power of ten of the result', () {
        const settings = FormatSettings(mode: NumberFormatMode.sci, digits: 3);
        final value = RationalValue.fromInt(1500);
        final result = Formatter.format(value, settings);
        expect(result.exponent, 3);
        expect(chip(styleWith(mode: NumberFormatMode.sci, digits: 3), value), [
          '${result.integerDigits}.${result.fractionDigits}',
          '×',
          '10',
          '3',
        ]);
      });

      test('digit grouping can be switched off', () {
        final value = RationalValue.fromInt(1234567);
        expect(chip(styleWith(), value), ['1\u2009234\u2009567']);
        expect(chip(styleWith(grouping: false), value), ['1234567']);
      });
    });

    test('chip content creates no anchors', () {
      final row = MathRow([
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ]);
      final result = lay(row);
      // Only root anchors (before/after the chip).
      expect(result.anchors.length, 2);
    });
  });

  group('anchors', () {
    test('every row reports all positions', () {
      final row = MathRow([
        ...chars('1+').nodes,
        FractionNode(numerator: chars('2'), denominator: chars('3')),
      ]);
      final result = lay(row);
      // Root: 3 nodes → 4; numerator: 2; denominator: 2.
      expect(result.anchors.length, 8);
      final cursors = result.anchors.map((a) => a.cursor).toSet();
      expect(cursors.length, 8);
    });

    test('an empty root row has exactly one anchor', () {
      final result = lay(MathRow([]));
      expect(result.anchors.length, 1);
      expect(result.anchors.single.cursor.index, 0);
    });
  });

  group('TextMeasureCache', () {
    test('the same key shares the painter, LRU evicts', () {
      final cache = TextMeasureCache(maxSize: 2);
      final a = cache.painter(
        'x',
        fontSize: 32,
        italic: true,
        tabular: false,
        color: style.text,
      );
      final b = cache.painter(
        'x',
        fontSize: 32,
        italic: true,
        tabular: false,
        color: style.text,
      );
      expect(identical(a, b), isTrue);
      cache.painter(
        'y',
        fontSize: 32,
        italic: true,
        tabular: false,
        color: style.text,
      );
      cache.painter(
        'z',
        fontSize: 32,
        italic: true,
        tabular: false,
        color: style.text,
      );
      expect(cache.length, 2);
      final a2 = cache.painter(
        'x',
        fontSize: 32,
        italic: true,
        tabular: false,
        color: style.text,
      );
      expect(identical(a, a2), isFalse);
    });
  });
}
