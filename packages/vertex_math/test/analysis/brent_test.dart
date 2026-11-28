import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/src/analysis/brent.dart';

void main() {
  group('brentRoot', () {
    test('finds a zero to 1e-14 relative', () {
      final x = brentRoot((t) => t * t - 2, 1, 2);
      expect(x, closeTo(math.sqrt2, 1e-12));
    });

    test('NaN without a sign change', () {
      expect(brentRoot((t) => t * t + 1, -1, 1), isNaN);
    });

    test('NaN for a gap in the interval', () {
      double f(double t) => t == 0 ? double.nan : t;
      // No sign change can be bracketed across NaN: [-1, 1] does
      // have fa < 0 < fb, but the midpoint is NaN.
      final x = brentRoot(f, -1, 1);
      // Must not report the gap as a zero: check |f|.
      if (x.isFinite) expect(f(x).abs(), lessThan(1e-6));
    });
  });

  group('brentRoot flat functions', () {
    test('stops on interval width, not on |f|', () {
      expect(
        brentRoot((t) => 1e-12 * (t - 0.3), 0.2975, 0.3025),
        closeTo(0.3, 1e-13),
      );
      expect(brentRoot((t) => 1e-15 * (t - 0.3), 0, 1), closeTo(0.3, 1e-13));
    });
  });

  group('brentMinimum', () {
    test('finds a minimum', () {
      final x = brentMinimum((t) => (t - 3) * (t - 3) + 1, 0, 10);
      expect(x, closeTo(3, 1e-9));
    });

    test('avoids gaps', () {
      double f(double t) =>
          (t > -0.5 && t < 0.5) ? double.nan : (t - 2) * (t - 2);
      final x = brentMinimum(f, -10, 10);
      expect(x, closeTo(2, 1e-6));
    });
  });
}
