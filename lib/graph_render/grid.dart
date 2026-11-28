import 'dart:math' as math;

/// Grid and axis calculation (concept 8.5, pure functions).
abstract final class GridMath {
  /// Major step from {1, 2, 5} × 10ᵏ such that the on-screen spacing is
  /// between 72 and 160 dp. If no step fits exactly (gap between factor
  /// 2 and 5), the one closest to the geometric mean (116 dp) is chosen,
  /// the smaller one on a tie.
  static double majorStep(double unitsPerPx) {
    assert(unitsPerPx > 0);
    final minStep = 72 * unitsPerPx;
    final mag = math.pow(10, _log10(minStep).floorToDouble()).toDouble();
    double? inside;
    double? outside;
    var outsideDist = double.infinity;
    for (final m in [1.0, 2.0, 5.0, 10.0]) {
      final step = m * mag;
      final px = step / unitsPerPx;
      if (px >= 72 && px <= 160) {
        inside = step; // ascending: the last (= largest) wins
      } else {
        final dist = (math.log(px) - math.log(116)).abs();
        if (dist < outsideDist) {
          outsideDist = dist;
          outside = step;
        }
      }
    }
    return inside ?? outside ?? mag;
  }

  /// Degree steps of the x axis for DEG + trigonometric function
  /// (concept 8.5).
  static const List<double> degreeSteps = [15, 30, 45, 90, 180, 360, 720];

  /// Major step in degrees: from [degreeSteps] by the same rule as
  /// [majorStep] (72–160 dp, otherwise closest to 116 dp). If the scale
  /// is far outside (strong zoom), [majorStep] applies.
  static double majorStepDegrees(double unitsPerPx) {
    assert(unitsPerPx > 0);
    if (degreeSteps.first / unitsPerPx > 160 ||
        degreeSteps.last / unitsPerPx < 72) {
      return majorStep(unitsPerPx);
    }
    double? inside;
    double? outside;
    var outsideDist = double.infinity;
    for (final step in degreeSteps) {
      final px = step / unitsPerPx;
      if (px >= 72 && px <= 160) {
        inside = step; // ascending: the last (= largest) wins
      } else {
        final dist = (math.log(px) - math.log(116)).abs();
        if (dist < outsideDist) {
          outsideDist = dist;
          outside = step;
        }
      }
    }
    return inside ?? outside!;
  }

  /// Minor step for a degree step: 180° and more /4 (45°, 90° …),
  /// otherwise /3 (90° → 30°); other steps as in [minorStep].
  static double minorStepDegrees(double major) {
    if (!degreeSteps.contains(major)) return minorStep(major);
    return major >= 180 ? major / 4 : major / 3;
  }

  /// Minor step: major/5, for factor 2 major/4.
  static double minorStep(double major) {
    final mag = math.pow(10, _log10(major).floorToDouble()).toDouble();
    final factor = (major / mag).round();
    return factor == 2 ? major / 4 : major / 5;
  }

  /// All multiples of [step] in [`min`, `max`].
  static List<double> lines(double min, double max, double step) {
    if (!(step > 0) || !(min < max)) return const [];
    final result = <double>[];
    var k = (min / step).ceil();
    // Protection against extreme zoom levels.
    for (var i = 0; i < 10000; i++) {
      final v = k * step;
      if (v > max + step * 1e-9) break;
      if (v >= min - step * 1e-9) result.add(v == 0 ? 0.0 : v);
      k++;
    }
    return result;
  }

  /// Axis label: integers without decimals, otherwise minimal decimal
  /// places (quantized to [step]); |v| ≥ 1e6 or < 1e-3 in scientific
  /// notation (`2×10⁶`).
  static String label(double v, double step, String separator) {
    if (v == 0) return '0';
    final sign = v < 0 ? '−' : '';
    final a = v.abs();
    var e = _exponent10(a);
    // Mantissa decimals that tell neighbouring lines apart: the step
    // relative to the value. Four are the minimum; far from the origin
    // (1 000 005 at step 5) more are needed, otherwise every line reads
    // "1×10⁶".
    final needed = e - _exponent10(step);
    final plainIsShorter = e >= 6 && e <= 14 && needed > 4;
    if ((e >= 6 || e <= -4) && !plainIsShorter) {
      final digits = needed.clamp(4, 15);
      var mantissa = a / math.pow(10.0, e);
      // Rounding can yield 10 (9.99996 → 10).
      if (double.parse(mantissa.toStringAsFixed(digits)) >= 10) {
        e++;
        mantissa = a / math.pow(10.0, e);
      }
      var m = mantissa.toStringAsFixed(digits);
      m = m.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
      return '$sign${m.replaceAll('.', separator)}×10${_sup(e)}';
    }
    final decimals = math.max(0, -_exponent10(step));
    var s = a.toStringAsFixed(decimals.clamp(0, 12));
    if (s.contains('.')) {
      s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    }
    return '$sign${s.replaceAll('.', separator)}';
  }

  static double _log10(double v) => math.log(v) / math.ln10;

  /// Decimal exponent ⌊log₁₀ v⌋ (v > 0), corrected for rounding errors
  /// of [_log10] at exact powers of ten (1e6 → 5.999… → 6).
  static int _exponent10(double v) {
    var e = _log10(v).floor();
    if (v >= math.pow(10.0, e + 1) * (1 - 1e-12)) {
      e++;
    } else if (v < math.pow(10.0, e) * (1 - 1e-12)) {
      e--;
    }
    return e;
  }

  static String _sup(int e) {
    const map = {
      '0': '⁰',
      '1': '¹',
      '2': '²',
      '3': '³',
      '4': '⁴',
      '5': '⁵',
      '6': '⁶',
      '7': '⁷',
      '8': '⁸',
      '9': '⁹',
      '-': '⁻',
    };
    return e.toString().split('').map((c) => map[c]!).join();
  }
}
