import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';

double contrast(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('VxColors.functionPalette', () {
    test('ten different colors per theme', () {
      for (final theme in [VxColors.dark, VxColors.light]) {
        expect(theme.functionPalette, hasLength(10));
        expect(theme.functionPalette.toSet(), hasLength(10));
      }
    });

    test('contrast ≥ 3 to the background (graphical objects)', () {
      for (final theme in [VxColors.dark, VxColors.light]) {
        for (final color in theme.functionPalette) {
          expect(
            contrast(color, theme.bg),
            greaterThanOrEqualTo(3.0),
            reason: '$color on ${theme.brightness}',
          );
        }
      }
    });

    test('functionColor is cyclic', () {
      expect(VxColors.dark.functionColor(0), VxColors.dark.functionColor(10));
      expect(VxColors.dark.functionColor(3), VxColors.dark.functionPalette[3]);
    });
  });

  group('graphical objects (WCAG 1.4.11)', () {
    test('drag handles ≥ 3:1 on bg and surface1', () {
      for (final theme in [VxColors.dark, VxColors.light]) {
        for (final surface in [theme.bg, theme.surface1]) {
          expect(
            contrast(theme.handle, surface),
            greaterThanOrEqualTo(3.0),
            reason: 'handle on ${theme.brightness}',
          );
        }
      }
    });

    test('off switch: outline and knob ≥ 3:1', () {
      for (final theme in [VxColors.dark, VxColors.light]) {
        // Outline (text2) against the settings card, knob (text2)
        // against the track.
        expect(
          contrast(theme.text2, theme.surface1),
          greaterThanOrEqualTo(3.0),
        );
        expect(
          contrast(theme.text2, theme.surface3),
          greaterThanOrEqualTo(3.0),
        );
      }
    });
  });

  group('text contrasts (10.13)', () {
    test('text ≥ 4.5:1 in both themes (text3 excluded)', () {
      for (final theme in [VxColors.dark, VxColors.light]) {
        for (final entry in {
          'text1': theme.text1,
          'text2': theme.text2,
          'signal': theme.signal,
          'error': theme.error,
        }.entries) {
          expect(
            contrast(entry.value, theme.bg),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} on ${theme.brightness}',
          );
        }
        expect(
          contrast(theme.onCommit, theme.commit),
          greaterThanOrEqualTo(4.5),
          reason: 'onCommit on ${theme.brightness}',
        );
      }
    });
  });
}
