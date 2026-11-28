import 'package:meta/meta.dart';

import '../number/value.dart';

/// Physical constant (CONST picker).
///
/// Exact values (fixed by definition) are [RationalValue], measured
/// ones [RealValue]. [symbol] is the formula symbol, [unit] the SI unit
/// for display (universal, no l10n).
@immutable
final class PhysicalConstant {
  const PhysicalConstant({
    required this.id,
    required this.symbol,
    required this.name,
    required this.unit,
    required this.value,
  });

  /// Identifier (`'c'`, `'h'`, …).
  final String id;

  /// Formula symbol (`c`, `h`, `ℏ`, `G`, `e`, `Nₐ`, `k`).
  final String symbol;

  /// Name, e.g. "Speed of light".
  final String name;

  /// Unit for display.
  final String unit;

  /// Value (exact or approximate, see above).
  final Value value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is PhysicalConstant && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

/// Physical constants (CODATA recommendation; SI units).
///
/// `static final` instead of `const`: [BigInt] cannot be constructed as
/// a constant.
abstract final class PhysicalConstants {
  static final List<PhysicalConstant> all = [
    PhysicalConstant(
      id: 'c',
      symbol: 'c',
      name: 'Speed of light',
      unit: 'm/s',
      value: RationalValue(BigInt.from(299792458), BigInt.one),
    ),
    PhysicalConstant(
      id: 'h',
      symbol: 'h',
      name: 'Planck constant',
      unit: 'J·s',
      value: RationalValue(BigInt.from(662607015), BigInt.from(10).pow(42)),
    ),
    PhysicalConstant(
      id: 'hbar',
      symbol: 'ℏ',
      name: 'Reduced Planck constant',
      unit: 'J·s',
      value: RealValue(1.054571817e-34),
    ),
    PhysicalConstant(
      id: 'G',
      symbol: 'G',
      name: 'Gravitational constant',
      unit: 'm³/kg·s²',
      value: RealValue(6.67430e-11),
    ),
    PhysicalConstant(
      id: 'e_charge',
      symbol: 'e',
      name: 'Elementary charge',
      unit: 'C',
      value: RationalValue(BigInt.from(1602176634), BigInt.from(10).pow(28)),
    ),
    PhysicalConstant(
      id: 'NA',
      symbol: 'Nₐ',
      name: 'Avogadro constant',
      unit: '1/mol',
      value: RationalValue(
        BigInt.from(602214076) * BigInt.from(10).pow(15),
        BigInt.one,
      ),
    ),
    PhysicalConstant(
      id: 'k',
      symbol: 'k',
      name: 'Boltzmann constant',
      unit: 'J/K',
      value: RationalValue(BigInt.from(1380649), BigInt.from(10).pow(29)),
    ),
  ];

  /// By [id] (`null` if unknown).
  static PhysicalConstant? byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }
}
