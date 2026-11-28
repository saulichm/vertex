import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Layout classes, see concept 5.7.
enum VxBreakpoint {
  /// < 600 dp: phone layout.
  compact,

  /// 600–839 dp: phone layout, keypad max. 560 dp, centered.
  medium,

  /// ≥ 840 dp: two columns (calculator + graph), if the height is also
  /// sufficient (see [useExpandedLayout]).
  expanded,
}

/// Determines the layout class for [width].
VxBreakpoint breakpointForWidth(double width) {
  if (width >= VxTokens.breakpointExpanded) return VxBreakpoint.expanded;
  if (width >= VxTokens.breakpointMedium) return VxBreakpoint.medium;
  return VxBreakpoint.compact;
}

/// Determines the layout class from the context.
VxBreakpoint breakpointOf(BuildContext context) =>
    breakpointForWidth(MediaQuery.sizeOf(context).width);

/// Landscape arrangement (concept 5.6): landscape and flat (phone in
/// landscape) or wide but too flat for two columns. Many phones are
/// wider than 840 dp in landscape; they are recognized by their low
/// height. Tall landscape areas below expanded (split screen) keep the
/// portrait arrangement, the column fits there.
bool useLandscapeLayout(BuildContext context) {
  if (breakpointOf(context) == VxBreakpoint.expanded) {
    return !useExpandedLayout(context);
  }
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.height < VxTokens.landscapeMaxHeight;
}

/// Two-column tablet layout (concept 5.7): wide and tall enough.
bool useExpandedLayout(BuildContext context) =>
    breakpointOf(context) == VxBreakpoint.expanded &&
    MediaQuery.sizeOf(context).height >= VxTokens.expandedMinHeight;
