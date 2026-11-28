import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/widgets/vx_dialog.dart';
import 'package:vertex/design/widgets/vx_popover.dart';
import 'package:vertex/design/widgets/vx_sheet.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/keypad/function_deck.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/graph.dart';

import '../test_harness.dart';

/// Pumps [child] with l10n, optionally with reduced motion.
Future<void> pumpMotion(
  WidgetTester tester,
  Widget child, {
  bool reduced = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // At app level: dialogs/sheets run as routes outside the page
        // tree and must see the reduction as well.
        // copyWith keeps size & co. (a plain MediaQueryData would be empty).
        builder: reduced
            ? (context, routeChild) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: routeChild!,
              )
            : null,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump();
}

/// Opener button that calls [open].
Widget opener(void Function(BuildContext) open) => Builder(
  builder: (context) =>
      TextButton(onPressed: () => open(context), child: const Text('open')),
);

Future<void> tapOpen(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pump();
  // In the middle of the 90 ms transition.
  await tester.pump(const Duration(milliseconds: 45));
}

void main() {
  group('reduced motion: transitions', () {
    testWidgets('dialog only fades (no zoom)', (tester) async {
      await pumpMotion(
        tester,
        opener(
          (context) => VxDialog.confirm(
            context: context,
            title: 'T',
            message: 'M',
            cancelLabel: 'Nein',
            confirmLabel: 'Ja',
          ),
        ),
        reduced: true,
      );
      await tapOpen(tester);
      expect(find.byType(FadeTransition), findsWidgets);
      expect(
        find.ancestor(
          of: find.text('M'),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      await tester.tap(find.text('Nein'));
      await tester.pumpAndSettle();
    });

    testWidgets('dialog scales without reduction (control)', (tester) async {
      await pumpMotion(
        tester,
        opener(
          (context) => VxDialog.confirm(
            context: context,
            title: 'T',
            message: 'M',
            cancelLabel: 'Nein',
            confirmLabel: 'Ja',
          ),
        ),
      );
      await tapOpen(tester);
      expect(
        find.ancestor(
          of: find.text('M'),
          matching: find.byType(ScaleTransition),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Nein'));
      await tester.pumpAndSettle();
    });

    testWidgets('popover only fades (no zoom)', (tester) async {
      await pumpMotion(
        tester,
        opener(
          (context) => VxPopover.show<void>(
            context: context,
            anchor: const Rect.fromLTWH(300, 300, 100, 40),
            builder: (_) => const Text('Content'),
          ),
        ),
        reduced: true,
      );
      await tapOpen(tester);
      expect(find.byType(FadeTransition), findsWidgets);
      expect(
        find.ancestor(
          of: find.text('Content'),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    });

    testWidgets('sheet fades instead of sliding', (tester) async {
      await pumpMotion(
        tester,
        opener(
          (context) => VxSheet.show<void>(
            context: context,
            builder: (_) => const Text('S'),
          ),
        ),
        reduced: true,
      );
      await tapOpen(tester);
      expect(find.byType(FadeTransition), findsWidgets);
      expect(
        find.ancestor(
          of: find.text('S'),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    });

    testWidgets('sheet slides without reduction (control)', (tester) async {
      await pumpMotion(
        tester,
        opener(
          (context) => VxSheet.show<void>(
            context: context,
            builder: (_) => const Text('S'),
          ),
        ),
      );
      await tapOpen(tester);
      expect(
        find.ancestor(
          of: find.text('S'),
          matching: find.byType(SlideTransition),
        ),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    });
  });

  group('reduced motion: deck and toggle', () {
    Future<void> pumpDeck(WidgetTester tester, DeckPage page) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, routeChild) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: routeChild!,
            ),
            home: Scaffold(
              body: FunctionDeck(page: page, onPage: (_) {}, rowHeight: 48),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('deck jumps immediately', (tester) async {
      await pumpDeck(tester, DeckPage.std);
      await pumpDeck(tester, DeckPage.sys);
      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.controller!.page, 1.0);
    });

    testWidgets('toggle snaps without a duration', (tester) async {
      await pumpMotion(tester, const SettingsPage(), reduced: true);
      final switches = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .where(
            (c) =>
                c.duration == Duration.zero ||
                c.duration == const Duration(milliseconds: 160),
          )
          .toList();
      expect(switches, isNotEmpty);
      for (final s in switches) {
        expect(s.duration, Duration.zero);
      }
    });

    testWidgets('toggle animates without reduction (control)', (tester) async {
      await pumpMotion(tester, const SettingsPage());
      final switches = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .where(
            (c) =>
                c.duration == Duration.zero ||
                c.duration == const Duration(milliseconds: 160),
          )
          .toList();
      expect(switches, isNotEmpty);
      for (final s in switches) {
        expect(s.duration, const Duration(milliseconds: 160));
      }
    });
  });

  group('reduced motion: canvas', () {
    GraphViewport committed(ProviderContainer container) =>
        container.read(graphViewportProvider) ??
        GraphViewport.standard(container.read(graphCanvasSizeProvider).width);

    Future<ProviderContainer> pumpCanvas(
      WidgetTester tester, {
      bool reduced = false,
    }) async {
      await pumpMotion(tester, const GraphCanvas(), reduced: reduced);
      return containerOf(tester);
    }

    testWidgets('double tap zooms with a delay (control)', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(400, 300));
      // During the 220 ms animation the committed state stays …
      await tester.pump();
      expect(committed(container).unitsPerPxX, before.unitsPerPxX);
      await tester.pump(const Duration(milliseconds: 100));
      expect(committed(container).unitsPerPxX, before.unitsPerPxX);
      await tester.pump(const Duration(milliseconds: 100));
      expect(committed(container).unitsPerPxX, before.unitsPerPxX);
      // … only at the end is the scale halved (×2).
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        committed(container).unitsPerPxX,
        moreOrLessEquals(before.unitsPerPxX / 2, epsilon: 1e-9),
      );
    });

    testWidgets('double tap zooms immediately', (tester) async {
      final container = await pumpCanvas(tester, reduced: true);
      final before = committed(container);
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(400, 300));
      await tester.pump();
      final after = committed(container);
      expect(
        after.unitsPerPxX,
        moreOrLessEquals(before.unitsPerPxX / 2, epsilon: 1e-9),
      );
      // No follow-on movement.
      await tester.pump(const Duration(milliseconds: 500));
      expect(committed(container).unitsPerPxX, after.unitsPerPxX);
    });

    testWidgets('fling does not carry on', (tester) async {
      final container = await pumpCanvas(tester, reduced: true);
      await tester.flingFrom(
        const Offset(400, 300),
        const Offset(-400, 0),
        1500,
      );
      await tester.pump();
      final atRelease = committed(container);
      await tester.pump(const Duration(milliseconds: 500));
      expect(committed(container).centerX, atRelease.centerX);
      expect(committed(container).centerY, atRelease.centerY);
    });
  });
}
