import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/shared/number_text.dart';
import 'package:vertex/model/viewport.dart';

void main() {
  const size = Size(400, 800);

  group('visibleRange / viewportForRange', () {
    test('the range covers only the part above the sheet', () {
      final standard = GraphViewport.standard(400, obscuredBottomPx: 360);
      final r = visibleRange(standard, size, obscuredBottom: 360);
      expect(r.xMin, closeTo(-10, 1e-9));
      expect(r.xMax, closeTo(10, 1e-9));
      // 440 visible px at 0.05 units: ±11 around the origin.
      expect(r.yMin, closeTo(-11, 1e-9));
      expect(r.yMax, closeTo(11, 1e-9));
    });

    test('an applied range fills the visible part', () {
      final viewport = viewportForRange(
        (xMin: -2, xMax: 2, yMin: -1, yMax: 3),
        size,
        obscuredBottom: 360,
      )!;
      final view = PlotViewport.fromGraph(viewport, size);
      // Top edge and the sheet edge (y = 440 px) show the entered bounds.
      expect(view.toWorld(Offset.zero).$2, closeTo(3, 1e-9));
      expect(view.toWorld(const Offset(0, 440)).$2, closeTo(-1, 1e-9));
      expect(view.xMin, closeTo(-2, 1e-9));
      expect(view.xMax, closeTo(2, 1e-9));
    });

    test('round trip', () {
      const range = (xMin: 1.5, xMax: 4.0, yMin: -7.0, yMax: 9.0);
      final viewport = viewportForRange(range, size, obscuredBottom: 300)!;
      final back = visibleRange(viewport, size, obscuredBottom: 300);
      expect(back.xMin, closeTo(1.5, 1e-9));
      expect(back.yMin, closeTo(-7, 1e-9));
      expect(back.yMax, closeTo(9, 1e-9));
    });

    test('beyond the zoom limits or invalid: null instead of clamping', () {
      RangeBounds x(double a, double b) => (xMin: a, xMax: b, yMin: 0, yMax: 1);
      expect(viewportForRange(x(0, 1e15), size), isNull);
      expect(viewportForRange(x(0, 1e-11), size), isNull);
      expect(viewportForRange(x(2, 1), size), isNull);
      expect(viewportForRange(x(0, double.infinity), size), isNull);
      expect(viewportForRange(x(0, 1), size), isNotNull);
    });
  });

  group('formatRangeBound', () {
    test('six digits of the span at normal zoom', () {
      expect(formatRangeBound(-28.2347222222, 40), '-28.2347');
      expect(formatRangeBound(10, 20), '10');
      expect(formatRangeBound(0, 20), '0');
      expect(formatRangeBound(0.5, 1), '0.5');
    });

    test('zoomed in far from the origin: the bounds stay distinct', () {
      final lo = formatRangeBound(999.9995, 0.001);
      final hi = formatRangeBound(1000.0005, 0.001);
      expect(lo, '999.9995');
      expect(hi, '1000.0005');
      expect(double.parse(lo), lessThan(double.parse(hi)));
    });

    test('small values in plain decimals', () {
      expect(formatRangeBound(1.5e-7, 1e-7), '0.00000015');
    });

    test('huge values: compact form, parseable', () {
      final s = formatRangeBound(1.5e47, 1e47);
      expect(s, '1.5e47');
      expect(double.parse(s), 1.5e47);
    });
  });

  group('displayRangeBound', () {
    test('minus, separator and ×10ⁿ instead of e notation', () {
      expect(displayRangeBound('-28.2347', ','), '−28,2347');
      expect(displayRangeBound('1.5e47', '.'), '1.5×10⁴⁷');
      expect(displayRangeBound('-2e-12', ','), '−2×10⁻¹²');
    });
  });
}
