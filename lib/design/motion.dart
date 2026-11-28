import 'package:flutter/material.dart';

/// Animation tokens, see concept 9.9.
abstract final class VxMotion {
  /// Small elements appearing, preview crossfade.
  static const Duration fast = Duration(milliseconds: 90);

  /// Base for fade-ins, error text.
  static const Duration base = Duration(milliseconds: 160);

  /// Area switch (segment), commit.
  static const Duration emphasized = Duration(milliseconds: 240);

  /// Hero (mini graph → canvas).
  static const Duration hero = Duration(milliseconds: 320);

  /// Segment switch: crossfade + slide (concept 4.3).
  static const Duration tabSwitch = Duration(milliseconds: 200);

  /// Slide distance for the segment switch.
  static const double tabSlide = 12;

  /// Curve for appearing.
  static const Curve appear = Curves.easeOutCubic;

  /// Curve for position changes.
  static const Curve move = Curves.easeInOutCubic;

  /// Spring for sheets (damping ratio 0.9, stiffness 420).
  /// Damping c = 2·0.9·√420 ≈ 36.9.
  static const SpringDescription sheetSpring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 36.9,
  );

  /// `true` when reduced motion is active (concept 9.9).
  static bool reducedMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);
}
