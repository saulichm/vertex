import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  String decimal(Value v) => Formatter.format(
    v,
    const FormatSettings(separator: '.'),
  ).toDisplayString(separator: '.', grouping: false, includeEquality: false);

  group('physical constants', () {
    test('seven constants with unique symbols', () {
      expect(PhysicalConstants.all, hasLength(7));
      final symbols = PhysicalConstants.all.map((c) => c.symbol).toSet();
      expect(symbols, hasLength(7));
      final ids = PhysicalConstants.all.map((c) => c.id).toSet();
      expect(ids, hasLength(7));
      for (final c in PhysicalConstants.all) {
        expect(c.name, isNotEmpty);
        expect(c.unit, isNotEmpty);
        expect(PhysicalConstants.byId(c.id), same(c));
      }
      expect(PhysicalConstants.byId('xx'), isNull);
    });

    test('exact values (by definition)', () {
      expect(decimal(PhysicalConstants.byId('c')!.value), '299792458');
      expect(decimal(PhysicalConstants.byId('h')!.value), '6.62607015×10⁻³⁴');
      expect(
        decimal(PhysicalConstants.byId('e_charge')!.value),
        '1.602176634×10⁻¹⁹',
      );
      expect(decimal(PhysicalConstants.byId('NA')!.value), '6.02214076×10²³');
      expect(decimal(PhysicalConstants.byId('k')!.value), '1.380649×10⁻²³');
    });

    test('measured values (approximate)', () {
      expect(PhysicalConstants.byId('hbar')!.value, isA<RealValue>());
      expect(PhysicalConstants.byId('G')!.value, isA<RealValue>());
      expect(decimal(PhysicalConstants.byId('G')!.value), '6.6743×10⁻¹¹');
    });
  });
}
