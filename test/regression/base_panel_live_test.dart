import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/preview.dart';
import 'package:vertex_math/vertex_math.dart';

/// The number system conversion follows the input while typing.
void main() {
  late ProviderContainer container;
  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  void type(String text) {
    final editor = container.read(calculatorEditorProvider.notifier);
    for (final c in text.split('')) {
      editor.handleAction(InsertCharAction(c));
    }
  }

  test('a single number and a sum convert before =', () {
    expect(container.read(baseConversionValueProvider), isNull);
    type('255');
    expect(
      container.read(baseConversionValueProvider),
      RationalValue.fromInt(255),
    );
    type('+1');
    expect(
      container.read(baseConversionValueProvider),
      RationalValue.fromInt(256),
    );
  });

  test('incomplete input and a free x have no value', () {
    type('2+');
    expect(container.read(baseConversionValueProvider), isNull);
    container
        .read(calculatorEditorProvider.notifier)
        .handleAction(const ClearAction());
    type('x+1');
    expect(container.read(baseConversionValueProvider), isNull);
  });

  test('after = the confirmed result is converted', () {
    type('7+8');
    container
        .read(calculatorEditorProvider.notifier)
        .handleAction(const CommitAction());
    expect(
      container.read(baseConversionValueProvider),
      RationalValue.fromInt(15),
    );
  });
}
