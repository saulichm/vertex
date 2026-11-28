import 'package:flutter/widgets.dart';

/// Global key of the graph canvas (morph flight of the function card,
/// concept 9.9: target rectangle, also from offstage). The graph page
/// puts it on its canvas; the function card of the calculator reads the
/// rectangle.
final GlobalKey graphCanvasKey = GlobalKey(debugLabel: 'graphCanvas');
