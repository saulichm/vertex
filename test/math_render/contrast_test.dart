import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/design/theme.dart';
import 'package:vertex/math_render/math_style.dart';
import 'package:vertex/math_render/math_view.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('placeholder outline and ghost parenthesis reach 3:1 '
        '(${brightness.name})', (tester) async {
      late MathStyle style;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildVxTheme(brightness),
          home: Builder(
            builder: (context) {
              style = mathStyleOf(context, fontSize: 32);
              return const SizedBox();
            },
          ),
        ),
      );
      final colors = brightness == Brightness.dark
          ? VxColors.dark
          : VxColors.light;
      expect(_contrast(style.tertiary, colors.bg), greaterThanOrEqualTo(3));
    });
  }
}
